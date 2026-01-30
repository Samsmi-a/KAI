import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt; 
import 'package:audioplayers/audioplayers.dart'; 

void main() { runApp(const KryptonApp()); }

class KryptonApp extends StatelessWidget {
  const KryptonApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Krypton AI',
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF050505),
        primaryColor: Colors.grey[900],
        useMaterial3: true,
      ),
      home: const LoginScreen(),
      debugShowCheckedModeBanner: false,
    );
  }
}

// ----------------------------------------
// LoginScreen
// ----------------------------------------
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _passController = TextEditingController();
  bool _isAuthenticating = false;
  bool _isRegisterMode = false;
  String _statusText = "INSERT COMMAND KEY";

  Future<void> _submit() async {
    final name = _nameController.text.trim(); final pass = _passController.text.trim();
    if (name.isEmpty || pass.isEmpty) return;
    setState(() { _isAuthenticating = true; _statusText = _isRegisterMode ? "ENCODING NEW DNA..." : "SCANNING GENETIC SIGNATURE..."; });

    try {
      final String baseUrl = kIsWeb ? 'http://127.0.0.1:8000' : 'http://10.0.2.2:8000';
      final String endpoint = _isRegisterMode ? '/register' : '/login';
      final response = await http.post(Uri.parse('$baseUrl$endpoint'), headers: {'Content-Type': 'application/json'}, body: jsonEncode({'username': name, 'passcode': pass}));
      final data = jsonDecode(response.body);
      
      if (data['status'] == 'success') {
        setState(() => _statusText = "IDENTITY VERIFIED");
        await Future.delayed(const Duration(seconds: 1));
        if (!mounted) return;
        Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => ChatScreen(username: name)));
      } else {
        setState(() { _statusText = "ACCESS DENIED"; _isAuthenticating = false; });
      }
    } catch (e) { setState(() { _statusText = "CONNECTION ERROR"; _isAuthenticating = false; }); }
  }

  @override
  Widget build(BuildContext context) {
    final Color primaryColor = _isRegisterMode ? Colors.redAccent : Colors.white;
    return Scaffold(
      body: Center(child: SingleChildScrollView(child: Padding(padding: const EdgeInsets.all(40.0), child: Column(children: [
        Icon(_isRegisterMode ? Icons.fingerprint : Icons.vpn_key_sharp, size: 80, color: primaryColor.withOpacity(0.5)),
        const SizedBox(height: 40), Text(_statusText, style: TextStyle(fontFamily: 'Courier', letterSpacing: 3.0, fontSize: 16, color: primaryColor.withOpacity(0.8))),
        const SizedBox(height: 40), 
        SizedBox(width: 250, child: TextField(controller: _nameController, style: TextStyle(color: primaryColor, fontFamily: 'Courier'), textAlign: TextAlign.center, decoration: InputDecoration(hintText: 'COMMANDER NAME', hintStyle: TextStyle(color: Colors.grey[800], fontSize: 12)))),
        const SizedBox(height: 20), 
        SizedBox(width: 250, child: TextField(controller: _passController, obscureText: true, style: TextStyle(color: primaryColor, fontFamily: 'Courier'), textAlign: TextAlign.center, decoration: InputDecoration(hintText: 'SECURITY CODE', hintStyle: TextStyle(color: Colors.grey[800], fontSize: 12)))),
        const SizedBox(height: 50),
        _isAuthenticating ? CircularProgressIndicator(color: primaryColor) : OutlinedButton(onPressed: _submit, style: OutlinedButton.styleFrom(side: BorderSide(color: primaryColor.withOpacity(0.5)), padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 15)), child: Text(_isRegisterMode ? "ENCODE DNA" : "INITIALIZE", style: TextStyle(color: primaryColor, letterSpacing: 2))),
        const SizedBox(height: 30), 
        TextButton(onPressed: () => setState(() { _isRegisterMode = !_isRegisterMode; _statusText = _isRegisterMode ? "NEW PROFILE SEQUENCE" : "INSERT COMMAND KEY"; }), child: Text(_isRegisterMode ? ">> SWITCH TO LOGIN <<" : ">> NEW COMMANDER? <<", style: TextStyle(color: Colors.grey[600], fontFamily: 'Courier', fontSize: 12))),
      ])))),
    );
  }
}

// ----------------------------------------
// ChatScreen
// ----------------------------------------
class ChatScreen extends StatefulWidget {
  final String username;
  const ChatScreen({super.key, required this.username});
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _controller = TextEditingController();
  final List<Map<String, dynamic>> _messages = [];
  final ImagePicker _picker = ImagePicker();
  final ScrollController _scrollController = ScrollController();
  final stt.SpeechToText _speech = stt.SpeechToText();
  final AudioPlayer _audioPlayer = AudioPlayer();
  
  bool _isLoading = false;
  bool _isListening = false;
  XFile? _selectedImage; 

  @override
  void initState() {
    super.initState();
    _initSpeech();
  }

  void _initSpeech() async {
    await _speech.initialize(onError: (val) => print('onError: $val'));
  }

  Future<void> _listen() async {
    if (!_isListening) {
      bool available = await _speech.initialize();
      if (available) {
        setState(() => _isListening = true);
        _speech.listen(
          onResult: (val) {
            setState(() => _controller.text = val.recognizedWords);
          },
          localeId: "zh_CN", 
        );
      }
    } else {
      setState(() => _isListening = false);
      _speech.stop();
      if (_controller.text.isNotEmpty) {
        // ⚡️ 语音录入结束，自动发送，且标记为 voice
        _sendMessage(fromVoice: true);
      }
    }
  }

  Future<void> _pickImage() async {
    final XFile? image = await _picker.pickImage(source: ImageSource.gallery);
    if (image != null) setState(() => _selectedImage = image);
  }

  Future<void> _playAudio(String base64String) async {
    try { await _audioPlayer.play(BytesSource(base64Decode(base64String))); } catch (e) { print("Audio Error: $e"); }
  }

  // ⚡️ 核心修改：增加 fromVoice 参数，默认为 false
  Future<void> _sendMessage({bool fromVoice = false}) async {
    final text = _controller.text.trim();
    if (text.isEmpty && _selectedImage == null) return; 

    if (_isListening) {
      _speech.stop();
      setState(() => _isListening = false);
    }

    setState(() {
      _messages.add({
        'text': text,
        'isUser': true,
        'localImagePath': _selectedImage?.path, 
      });
      _isLoading = true;
    });
    
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
    });

    final XFile? imageToSend = _selectedImage;
    _controller.clear();
    setState(() => _selectedImage = null);

    try {
      final String baseUrl = kIsWeb ? 'http://127.0.0.1:8000' : 'http://10.0.2.2:8000';
      String? base64Image;
      if (imageToSend != null) {
        final bytes = await imageToSend.readAsBytes();
        base64Image = base64Encode(bytes);
      }

      final response = await http.post(
        Uri.parse('$baseUrl/chat'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'username': widget.username, 
          'message': text.isEmpty ? "Visual Analysis Protocol Initiated" : text, 
          'image': base64Image,
          'require_audio': fromVoice // 👈 告诉后端是否需要语音
        }),
      ).timeout(const Duration(seconds: 90));

      if (response.statusCode == 200) {
        final data = jsonDecode(utf8.decode(response.bodyBytes));
        final String? audioB64 = data['audio_base64']; 

        setState(() {
          _messages.add({
            'text': data['text'],
            'isUser': false,
            'imgPayload': data['generated_image_url'] 
          });
        });

        if (audioB64 != null) _playAudio(audioB64);

      } else {
        setState(() => _messages.add({'text': 'Error: ${response.statusCode}', 'isUser': false}));
      }
    } catch (e) {
      setState(() => _messages.add({'text': 'Connection Lost: $e', 'isUser': false}));
    } finally {
      setState(() => _isLoading = false);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollController.hasClients) _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('CMD: ${widget.username.toUpperCase()}', style: const TextStyle(letterSpacing: 2.0, fontWeight: FontWeight.bold, fontSize: 16)),
        backgroundColor: Colors.black,
        centerTitle: true,
        automaticallyImplyLeading: false, 
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              itemCount: _messages.length,
              padding: const EdgeInsets.all(20),
              itemBuilder: (context, index) {
                final msg = _messages[index];
                final isUser = msg['isUser'];
                final localPath = msg['localImagePath'];
                final String? imgPayload = msg['imgPayload'];
                final bool isBase64 = imgPayload != null && !imgPayload.startsWith('http');

                return Align(
                  alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                    decoration: BoxDecoration(
                      color: isUser ? const Color(0xFF37474F) : const Color(0xFF263238),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.white10, width: 1),
                    ),
                    constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.75),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (localPath != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8.0),
                            child: kIsWeb 
                              ? Image.network(localPath, height: 150, fit: BoxFit.cover)
                              : Image.file(File(localPath), height: 150, fit: BoxFit.cover),
                          ),
                        if (imgPayload != null)
                           Padding(
                            padding: const EdgeInsets.only(bottom: 8.0),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: isBase64
                                ? Image.memory(base64Decode(imgPayload), fit: BoxFit.cover, errorBuilder: (ctx, err, stack) => const Icon(Icons.broken_image, color: Colors.red))
                                : Image.network(imgPayload, fit: BoxFit.cover),
                            ),
                          ),
                        if (msg['text'].toString().isNotEmpty)
                          Text(msg['text'], style: const TextStyle(color: Colors.white70, fontFamily: 'Courier')),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          if (_isLoading) const LinearProgressIndicator(color: Colors.blueAccent, backgroundColor: Colors.transparent),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            color: Colors.black,
            child: Column(
              children: [
                if (_selectedImage != null)
                  Container(
                    margin: const EdgeInsets.only(bottom: 10), height: 80,
                    decoration: BoxDecoration(color: Colors.grey[900], borderRadius: BorderRadius.circular(8), border: Border.all(color: Colors.blueAccent)),
                    child: Row(
                      children: [
                        const SizedBox(width: 10),
                        kIsWeb ? Image.network(_selectedImage!.path, width: 60, height: 60, fit: BoxFit.cover) : Image.file(File(_selectedImage!.path), width: 60, height: 60, fit: BoxFit.cover),
                        const SizedBox(width: 10), const Text("Visual Data Ready", style: TextStyle(color: Colors.white70)),
                        const Spacer(), IconButton(icon: const Icon(Icons.close, color: Colors.red), onPressed: () => setState(() => _selectedImage = null))
                      ],
                    ),
                  ),
                Row(
                  children: [
                    IconButton(onPressed: _pickImage, icon: const Icon(Icons.add_photo_alternate, color: Colors.blueGrey)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _controller,
                        style: const TextStyle(color: Colors.white),
                        decoration: InputDecoration(
                          hintText: _isListening ? 'Listening...' : 'Enter Command...', 
                          hintStyle: TextStyle(color: _isListening ? Colors.redAccent : Colors.grey[600]), 
                          filled: true, fillColor: Colors.grey[900], border: OutlineInputBorder(borderRadius: BorderRadius.circular(4), borderSide: BorderSide.none), contentPadding: const EdgeInsets.symmetric(horizontal: 16)
                        ),
                        // ⚡️ 打字回车 -> fromVoice: false
                        onSubmitted: (_) => _sendMessage(fromVoice: false),
                      ),
                    ),
                    const SizedBox(width: 8),
                    // 🎤 麦克风 -> 逻辑在 _listen 内部处理
                    GestureDetector(
                      onTap: _listen, 
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: _isListening ? Colors.redAccent : Colors.blueGrey[800],
                          shape: BoxShape.circle,
                        ),
                        child: Icon(_isListening ? Icons.mic : Icons.mic_none, color: Colors.white),
                      ),
                    ),
                    const SizedBox(width: 8),
                    // ⚡️ 点击发送按钮 -> fromVoice: false
                    IconButton(onPressed: () => _sendMessage(fromVoice: false), icon: const Icon(Icons.send_rounded, color: Colors.white70)),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}