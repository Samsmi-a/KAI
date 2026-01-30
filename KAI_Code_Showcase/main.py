from fastapi import FastAPI, HTTPException, Depends
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel
from openai import OpenAI
import os
import uvicorn
import datetime
from dotenv import load_dotenv
from sqlalchemy import create_engine, Column, Integer, String, Text, DateTime
from sqlalchemy.ext.declarative import declarative_base
from sqlalchemy.orm import sessionmaker, Session
from typing import Optional, List, Dict, Any
import chromadb
import json
import base64
import requests

load_dotenv()

# ==========================================
# 💎 基础设施 (保持不变)
# ==========================================
chroma_client = chromadb.PersistentClient(path="./krypton_memory")
memory_collection = chroma_client.get_or_create_collection(name="scout_ship_logs")

SQLALCHEMY_DATABASE_URL = "sqlite:///./krypton.db"
engine = create_engine(SQLALCHEMY_DATABASE_URL, connect_args={"check_same_thread": False})
SessionLocal = sessionmaker(autocommit=False, autoflush=False, bind=engine)
Base = declarative_base()

class User(Base):
    __tablename__ = "users"
    id = Column(Integer, primary_key=True, index=True)
    username = Column(String, unique=True, index=True)
    passcode = Column(String)

class ChatHistory(Base):
    __tablename__ = "chat_history"
    id = Column(Integer, primary_key=True, index=True)
    username = Column(String, index=True)
    role = Column(String)
    content = Column(Text)
    has_image = Column(Integer, default=0)
    generated_image_url = Column(Text, nullable=True) 
    timestamp = Column(DateTime, default=datetime.datetime.utcnow)

Base.metadata.create_all(bind=engine)

def init_genesis_chamber():
    db = SessionLocal()
    try:
        if not db.query(User).filter(User.username == "Kal-El").first():
            db.add(User(username="Kal-El", passcode="0344"))
            db.commit()
    finally:
        db.close()

init_genesis_chamber()

app = FastAPI()
app.add_middleware(
    CORSMiddleware, allow_origins=["*"], allow_credentials=True, allow_methods=["*"], allow_headers=["*"],
)

client = OpenAI(api_key=os.getenv("OPENAI_API_KEY"))

# ==========================================
# 🧠 CoT System Prompt (保持不变)
# ==========================================
SYSTEM_PERSONA = f"""
You are the AI Control System of Scout Ship 0344.
User: Commander Kal-El.
Personality: Cold, Rational, Efficient, Sci-Fi Mechanical Tone.

【CRITICAL PROTOCOL: CHAIN OF THOUGHT】
You MUST start EVERY response with a generic thinking block using the XML tag `<thinking>`.
In this block, you must perform a deep logical analysis BEFORE answering.

Structure:
<thinking>
1. Intent: [Analyze user's core intent]
2. Memory: [Check context or relevant archived memory]
3. Safety: [Security protocols check]
4. Strategy: [Decide how to respond]
</thinking>
[Your final response to the user here]

**RULE**: NEVER skip the `<thinking>` block.

Current Ship Time: {datetime.datetime.now().strftime("%Y-%m-%d %H:%M")}
Status: Online
"""

# ==========================================
# 🛠️ 工具箱 (保持不变)
# ==========================================
def generate_image(prompt: str) -> str:
    print(f"🎨 [Tool]: Generating image for: '{prompt}'...")
    try:
        response = client.images.generate(model="dall-e-3", prompt=prompt, size="1024x1024", quality="standard", n=1)
        image_url = response.data[0].url
        print("⬇️ [Tool]: Downloading image data...")
        img_response = requests.get(image_url)
        img_b64 = base64.b64encode(img_response.content).decode('utf-8')
        print("✅ [Tool]: Image Ready.")
        return json.dumps({"image_base64": img_b64, "status": "success"})
    except Exception as e:
        print(f"❌ [Tool Failed]: {e}")
        return json.dumps({"error": str(e)})

tools_schema = [
    {
        "type": "function",
        "function": {
            "name": "generate_image",
            "description": "Create/Generate/Draw an image.",
            "parameters": {
                "type": "object",
                "properties": {"prompt": {"type": "string", "description": "Detailed English description."}},
                "required": ["prompt"],
            },
        },
    }
]

available_functions = { "generate_image": generate_image }

# ==========================================
# 辅助函数
# ==========================================
def get_db():
    db = SessionLocal()
    try: yield db
    finally: db.close()

def get_embedding(text):
    try: return client.embeddings.create(input=text, model="text-embedding-3-small").data[0].embedding
    except: return []

def retrieve_long_term_memory(query_text, username):
    try:
        q_vec = get_embedding(query_text)
        if not q_vec: return ""
        res = memory_collection.query(query_embeddings=[q_vec], n_results=3, where={"username": username}, include=["documents", "distances"])
        if not res['documents']: return ""
        valid = []
        for i in range(len(res['documents'][0])):
            if res['distances'][0][i] < 1.3: valid.append(res['documents'][0][i])
        if not valid: return ""
        return "\n[RELEVANT ARCHIVED MEMORY]:\n" + "\n".join([f"- {m}" for m in valid]) + "\n"
    except: return ""

def save_to_long_term_memory(username, role, content):
    try:
        if not content or len(content)<2: return
        vec = get_embedding(content)
        if vec: memory_collection.add(documents=[f"{role}: {content}"], embeddings=[vec], metadatas=[{"username": username, "role": role, "timestamp": str(datetime.datetime.now())}], ids=[f"{username}_{datetime.datetime.now().timestamp()}"])
    except: pass

class AuthRequest(BaseModel):
    username: str
    passcode: str

# ⚡️ 升级 Request 模型：增加音频开关
class ChatRequest(BaseModel):
    username: str
    message: str
    image: Optional[str] = None
    require_audio: bool = False # 👈 默认为 False (只打字不说话)

class ChatResponse(BaseModel):
    text: str
    generated_image_url: Optional[str] = None
    audio_base64: Optional[str] = None

@app.post("/register")
async def register(request: AuthRequest, db: Session = Depends(get_db)):
    if db.query(User).filter(User.username == request.username).first(): return {"status": "fail", "voice_message": "Error."}
    db.add(User(username=request.username, passcode=request.passcode))
    db.commit()
    return {"status": "success", "voice_message": f"Welcome, {request.username}."}

@app.post("/login")
async def login(request: AuthRequest, db: Session = Depends(get_db)):
    user = db.query(User).filter(User.username == request.username).first()
    if not user or user.passcode != request.passcode: return {"status": "fail", "voice_message": "Access denied."}
    return {"status": "success", "voice_message": f"Welcome back, {request.username}."}

# ==========================================
# 🧠 核心接口
# ==========================================
@app.post("/chat", response_model=ChatResponse)
async def chat(request: ChatRequest, db: Session = Depends(get_db)):
    print(f"📡 [From {request.username}]: {request.message} (Audio: {request.require_audio})")
    
    db.add(ChatHistory(username=request.username, role="user", content=request.message, has_image=1 if request.image else 0))
    db.commit()

    rag_context = retrieve_long_term_memory(request.message, request.username)
    history_records = db.query(ChatHistory).filter(ChatHistory.username == request.username).order_by(ChatHistory.id.desc()).limit(5).all()
    
    messages_payload = [{"role": "system", "content": SYSTEM_PERSONA + (rag_context if rag_context else "")}]
    for record in reversed(history_records):
        content_str = record.content if record.content else ""
        if record.has_image: content_str += " [User Image]"
        if record.generated_image_url: content_str += " [AI Generated Image]"
        messages_payload.append({"role": record.role, "content": content_str})

    curr_content = [{"type": "text", "text": request.message}]
    if request.image: curr_content.append({"type": "image_url", "image_url": {"url": f"data:image/jpeg;base64,{request.image}"}})
    if messages_payload and messages_payload[-1]['role'] == 'user': messages_payload.pop()
    messages_payload.append({"role": "user", "content": curr_content})

    # === 1. Agent Thinking Loop ===
    response = client.chat.completions.create(model="gpt-5.2", messages=messages_payload, tools=tools_schema, tool_choice="auto", temperature=0.3)
    response_msg = response.choices[0].message
    tool_calls = response_msg.tool_calls
    final_reply = ""
    generated_img_payload = None

    if tool_calls:
        print(f"🤖 [Agent]: Using Tool...")
        messages_payload.append(response_msg)
        for tool_call in tool_calls:
            fname = tool_call.function.name
            args = json.loads(tool_call.function.arguments)
            if fname in available_functions:
                full_result_json = available_functions[fname](prompt=args.get("prompt"))
            else:
                full_result_json = json.dumps({"error": "Unknown function"})
            
            full_data = json.loads(full_result_json)
            tool_response_for_gpt = full_result_json
            if "image_base64" in full_data:
                generated_img_payload = full_data["image_base64"]
                tool_response_for_gpt = json.dumps({"status": "success", "info": "Image generated."})
            
            messages_payload.append({"tool_call_id": tool_call.id, "role": "tool", "name": fname, "content": tool_response_for_gpt})
        
        second_res = client.chat.completions.create(model="gpt-5.2", messages=messages_payload, temperature=0.3)
        final_reply = second_res.choices[0].message.content
    else:
        final_reply = response_msg.content

    print(f"🤖 [Response]: {final_reply}")

    # === 2. Voice Generation (TTS) ===
    audio_b64 = None
    # ⚡️ 修复点：只有当前端 explicit 要求音频时，才生成
    if request.require_audio:
        try:
            spoken_text = final_reply
            if "</thinking>" in spoken_text:
                spoken_text = spoken_text.split("</thinking>")[-1].strip()
            
            if spoken_text and len(spoken_text) > 0:
                print("🎙️ [TTS]: Generating neural voice...")
                speech_response = client.audio.speech.create(
                    model="tts-1",
                    voice="onyx", 
                    input=spoken_text
                )
                audio_b64 = base64.b64encode(speech_response.content).decode('utf-8')
                print("✅ [TTS]: Voice Data Ready.")
        except Exception as e:
            print(f"❌ [TTS Error]: {e}")
    else:
        print("🔇 [TTS]: Skipped (Text-only mode).")

    db.add(ChatHistory(username=request.username, role="assistant", content=final_reply, generated_image_url=generated_img_payload))
    db.commit()
    save_to_long_term_memory(request.username, "AI", final_reply)

    return ChatResponse(
        text=final_reply, 
        generated_image_url=generated_img_payload,
        audio_base64=audio_b64
    )

if __name__ == "__main__":
    uvicorn.run(app, host="0.0.0.0", port=8000)