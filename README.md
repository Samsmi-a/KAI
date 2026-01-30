## ✨ 核心功能 (Key Features)

- **🧠 深度思考链 (Chain-of-Thought)**: 引入 `<thinking>` 协议，强制模型在回答前进行逻辑推演，大幅降低幻觉。
- **📚 混合记忆系统 (Hybrid Memory)**: 结合 **ChromaDB (向量数据库)** 与 **SQLite**，实现对话历史与专业知识库的 RAG 检索。
- **🛠️ 工具调用 (Function Calling)**: Agent 可自主判断并调用 DALL-E 3 绘图或故障诊断模块。
- **🎙️ 全双工语音 (Full-Duplex Voice)**: 集成 OpenAI TTS 与 Flutter 语音识别，支持实时语音交流。
- **🏭 工业诊断模拟**: 内置 PyTorch 轻量化模型接口，支持对上传的设备图像/数据进行故障分析。
