import 'package:flutter/material.dart';
import '../models/ide_models.dart';
import '../services/backend_service.dart';

class IdeProvider extends ChangeNotifier {
  List<FileNode> _fileTree = [];
  final List<CodeTab> _openTabs = [];
  int _activeTabIndex = -1;
  
  List<String> _models = ['qwen2.5-coder', 'llama3', 'codellama', 'deepseek-coder', 'mistral'];
  String _selectedModel = 'qwen2.5-coder';
  
  final List<ChatMessage> _chatMessages = [];
  bool _isAIBusy = false;

  String _terminalLogs = 'Aura AI IDE Terminal Initialized.\nReady for code execution.\n\n';
  bool _isExecuting = false;
  bool _isBackendConnected = false;
  bool _isOllamaOnline = false;

  // Antigravity Layout & Navigation State
  int _activeSidebarIndex = 0; // 0: Explorer, 1: Search, 2: Git, 3: Debug, 4: Extensions
  bool _isSidebarVisible = true;
  bool _isCopilotVisible = true;
  bool _isTerminalVisible = true;
  String _activeTerminalTab = 'TERMINAL'; // TERMINAL, OUTPUT, PROBLEMS
  String _searchQuery = '';

  IdeProvider() {
    _init();
  }

  // Getters
  List<FileNode> get fileTree => _fileTree;
  List<CodeTab> get openTabs => _openTabs;
  int get activeTabIndex => _activeTabIndex;
  CodeTab? get activeTab => (_activeTabIndex >= 0 && _activeTabIndex < _openTabs.length) ? _openTabs[_activeTabIndex] : null;
  List<String> get models => _models;
  String get selectedModel => _selectedModel;
  List<ChatMessage> get chatMessages => _chatMessages;
  bool get isAIBusy => _isAIBusy;
  String get terminalLogs => _terminalLogs;
  bool get isExecuting => _isExecuting;
  bool get isBackendConnected => _isBackendConnected;
  bool get isOllamaOnline => _isOllamaOnline;

  int get activeSidebarIndex => _activeSidebarIndex;
  bool get isSidebarVisible => _isSidebarVisible;
  bool get isCopilotVisible => _isCopilotVisible;
  bool get isTerminalVisible => _isTerminalVisible;
  String get activeTerminalTab => _activeTerminalTab;
  String get searchQuery => _searchQuery;

  Future<void> _init() async {
    await checkSystemStatus();
    await refreshFileTree();

    openFile('README.md', defaultContent: '''# Welcome to Aura AI IDE 🚀

Aura AI IDE is a modern, high-performance editor powered by:
- 🤖 **Local Ollama Models** (Qwen2.5-Coder, Llama3, DeepSeek)
- 🐍 **Python FastAPI Backend Service**
- 🎨 **Flutter UI** with Glassmorphism Design

### Quick Start:
1. Explore project files in the left sidebar tree.
2. Select your local Ollama AI model in the top toolbar.
3. Use the right AI Copilot panel for code generation, bug fixes & refactoring.
4. Click **Run Code** to execute Python scripts or terminal commands!
''');

    _chatMessages.add(ChatMessage(
      id: '1',
      role: 'assistant',
      content: 'Hello! I am **Aura AI**, your local pair programming assistant. How can I help you write code today?',
      timestamp: DateTime.now(),
      model: _selectedModel,
    ));
    notifyListeners();
  }

  Future<void> checkSystemStatus() async {
    final health = await BackendService.checkHealth();
    _isBackendConnected = (health['status'] == 'online');
    _isOllamaOnline = (health['ollama_status'] == 'online');
    
    final fetchedModels = await BackendService.fetchModels();
    if (fetchedModels.isNotEmpty) {
      _models = fetchedModels;
      if (!_models.contains(_selectedModel)) {
        _selectedModel = _models.first;
      }
    }
    notifyListeners();
  }

  Future<void> refreshFileTree() async {
    _fileTree = await BackendService.fetchFileTree();
    notifyListeners();
  }

  void selectModel(String model) {
    _selectedModel = model;
    notifyListeners();
  }

  void setActiveSidebarIndex(int index) {
    if (_activeSidebarIndex == index && _isSidebarVisible) {
      _isSidebarVisible = false;
    } else {
      _activeSidebarIndex = index;
      _isSidebarVisible = true;
    }
    notifyListeners();
  }

  void toggleSidebar() {
    _isSidebarVisible = !_isSidebarVisible;
    notifyListeners();
  }

  void toggleCopilot() {
    _isCopilotVisible = !_isCopilotVisible;
    notifyListeners();
  }

  void toggleTerminal() {
    _isTerminalVisible = !_isTerminalVisible;
    notifyListeners();
  }

  void setActiveTerminalTab(String tab) {
    _activeTerminalTab = tab;
    _isTerminalVisible = true;
    notifyListeners();
  }

  void setSearchQuery(String query) {
    _searchQuery = query;
    notifyListeners();
  }

  Future<void> openFile(String path, {String? defaultContent}) async {
    final existingIndex = _openTabs.indexWhere((t) => t.path == path);
    if (existingIndex != -1) {
      _activeTabIndex = existingIndex;
      notifyListeners();
      return;
    }

    String content = defaultContent ?? '';
    if (defaultContent == null && _isBackendConnected) {
      content = await BackendService.readFile(path);
    }

    final filename = path.split('/').last;
    final newTab = CodeTab(
      path: path,
      title: filename.isEmpty ? path : filename,
      content: content,
      originalContent: content,
    );

    _openTabs.add(newTab);
    _activeTabIndex = _openTabs.length - 1;
    notifyListeners();
  }

  void closeTab(int index) {
    if (index < 0 || index >= _openTabs.length) return;
    _openTabs.removeAt(index);
    if (_activeTabIndex >= _openTabs.length) {
      _activeTabIndex = _openTabs.length - 1;
    }
    notifyListeners();
  }

  void setActiveTab(int index) {
    if (index >= 0 && index < _openTabs.length) {
      _activeTabIndex = index;
      notifyListeners();
    }
  }

  void updateActiveTabContent(String newContent) {
    if (activeTab != null) {
      activeTab!.content = newContent;
      activeTab!.isDirty = (newContent != activeTab!.originalContent);
      notifyListeners();
    }
  }

  Future<void> saveActiveTab() async {
    if (activeTab == null) return;
    final success = await BackendService.writeFile(activeTab!.path, activeTab!.content);
    if (success) {
      activeTab!.originalContent = activeTab!.content;
      activeTab!.isDirty = false;
      appendTerminalLog('Saved ${activeTab!.title} successfully.\n');
      refreshFileTree();
    } else {
      appendTerminalLog('Failed to save ${activeTab!.title}.\n');
    }
    notifyListeners();
  }

  Future<void> createNewFile(String path, {bool isDirectory = false}) async {
    final success = await BackendService.createFile(path, isDirectory: isDirectory);
    if (success) {
      appendTerminalLog('Created ${isDirectory ? "folder" : "file"}: $path\n');
      await refreshFileTree();
      if (!isDirectory) {
        openFile(path);
      }
    }
  }

  Future<void> deleteFile(String path) async {
    final success = await BackendService.deleteFile(path);
    if (success) {
      appendTerminalLog('Deleted: $path\n');
      _openTabs.removeWhere((t) => t.path == path);
      if (_activeTabIndex >= _openTabs.length) {
        _activeTabIndex = _openTabs.length - 1;
      }
      refreshFileTree();
    }
  }

  void _autoApplyCodeToEditor(String text) {
    final codeBlockRegex = RegExp(r'```(?:\w+)?\n([\s\S]*?)```');
    final match = codeBlockRegex.firstMatch(text);
    final extractedCode = (match != null && match.group(1) != null) ? match.group(1)!.trim() : null;

    if (extractedCode != null && extractedCode.isNotEmpty) {
      if (activeTab != null) {
        updateActiveTabContent(extractedCode);
      } else if (_openTabs.isNotEmpty) {
        setActiveTab(0);
        updateActiveTabContent(extractedCode);
      } else {
        openFile('main.py', defaultContent: extractedCode);
      }
    }
  }

  Future<void> sendChatMessage(String prompt) async {
    if (prompt.trim().isEmpty || _isAIBusy) return;

    final userMsg = ChatMessage(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      role: 'user',
      content: prompt,
      timestamp: DateTime.now(),
    );

    _chatMessages.add(userMsg);
    _isAIBusy = true;
    notifyListeners();

    final responseContent = await BackendService.aiChat(
      model: _selectedModel,
      messages: _chatMessages,
      activeFile: activeTab?.path,
      activeCode: activeTab?.content,
      openFiles: _openTabs.map((t) => t.path).toList(),
      terminalContext: _terminalLogs,
    );

    _autoApplyCodeToEditor(responseContent);

    final aiMsg = ChatMessage(
      id: (DateTime.now().millisecondsSinceEpoch + 1).toString(),
      role: 'assistant',
      content: responseContent,
      timestamp: DateTime.now(),
      model: _selectedModel,
    );

    _chatMessages.add(aiMsg);
    _isAIBusy = false;
    notifyListeners();
  }

  Future<void> aiExplainSelectedCode() async {
    if (activeTab == null || _isAIBusy) return;
    _isAIBusy = true;
    appendTerminalLog('AI Code Analysis requested for ${activeTab!.title}...\n');
    notifyListeners();

    final explanation = await BackendService.aiExplainCode(_selectedModel, activeTab!.content);

    _chatMessages.add(ChatMessage(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      role: 'assistant',
      content: explanation,
      timestamp: DateTime.now(),
      model: _selectedModel,
    ));

    _isAIBusy = false;
    notifyListeners();
  }

  Future<void> aiRefactorCode({String? instruction}) async {
    if (activeTab == null || _isAIBusy) return;
    _isAIBusy = true;
    appendTerminalLog('AI Refactor requested for ${activeTab!.title}...\n');
    notifyListeners();

    final refactored = await BackendService.aiRefactorCode(_selectedModel, activeTab!.content, instruction: instruction);

    _autoApplyCodeToEditor(refactored);

    _chatMessages.add(ChatMessage(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      role: 'assistant',
      content: refactored,
      timestamp: DateTime.now(),
      model: _selectedModel,
    ));

    _isAIBusy = false;
    notifyListeners();
  }

  Future<void> runActiveCode() async {
    if (_isExecuting) return;
    _isExecuting = true;
    _isTerminalVisible = true;
    _activeTerminalTab = 'TERMINAL';
    final filename = activeTab?.title ?? 'script';
    appendTerminalLog('--- Running $filename ---\n');
    notifyListeners();

    String cmd = '';
    String? code;
    String lang = 'python';

    if (activeTab != null && activeTab!.path.endsWith('.py')) {
      cmd = 'python3 ${activeTab!.path}';
      code = activeTab!.content;
    } else if (activeTab != null && activeTab!.path.endsWith('.dart')) {
      cmd = 'dart run ${activeTab!.path}';
      lang = 'dart';
    } else {
      final codeText = activeTab?.content.replaceAll('"', '\\"') ?? 'print("Hello Aura AI")';
      cmd = 'python3 -c "$codeText"';
    }

    final result = await BackendService.runCode(command: cmd, code: code, language: lang);

    if (result.stdout.isNotEmpty) {
      appendTerminalLog(result.stdout);
    }
    if (result.stderr.isNotEmpty) {
      appendTerminalLog('ERROR:\n${result.stderr}');
    }
    appendTerminalLog('Process exited with code ${result.exitCode}.\n\n');

    _isExecuting = false;
    notifyListeners();
  }

  void appendTerminalLog(String log) {
    _terminalLogs += log;
    notifyListeners();
  }

  void clearTerminal() {
    _terminalLogs = 'Terminal cleared.\n';
    notifyListeners();
  }
}
