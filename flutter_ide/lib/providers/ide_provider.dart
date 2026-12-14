import 'dart:convert';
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
  int _autocompleteContextLength = 4096;

  String _terminalLogs = 'Aura AI IDE Terminal Initialized.\nReady for code execution.\n\n';
  bool _isExecuting = false;
  bool _isBackendConnected = false;
  bool _isOllamaOnline = false;
  String _workspacePath = '';

  // Sandbox State
  SandboxResult? _lastSandboxResult;
  SandboxStatus? _sandboxStatus;
  String _sandboxLanguage = 'python';
  String _sandboxCode = '';
  bool _isSandboxRunning = false;
  final List<String> _blockedAlerts = [];
  List<SandboxSessionRecord> _sandboxSessions = [];
  List<TestResultRecord> _testResults = [];
  Map<String, dynamic>? _lastSecuritySuite;
  Map<String, dynamic>? _lastLatencyBenchmark;
  Map<String, dynamic>? _lastStorageBenchmark;
  bool _isBenchmarkRunning = false;

  // Antigravity Layout & Navigation State
  int _activeSidebarIndex = 0; // 0: Explorer, 1: Search, 2: Git, 3: Debug, 4: Extensions
  bool _isSidebarVisible = true;
  bool _isCopilotVisible = true;
  bool _isTerminalVisible = true;
  String _activeTerminalTab = 'TERMINAL'; // TERMINAL, OUTPUT, PROBLEMS
  bool _isSandboxWindowOpen = false;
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
  int get autocompleteContextLength => _autocompleteContextLength;
  String get terminalLogs => _terminalLogs;
  bool get isExecuting => _isExecuting;
  bool get isBackendConnected => _isBackendConnected;
  bool get isOllamaOnline => _isOllamaOnline;
  String get workspacePath => _workspacePath;

  SandboxResult? get lastSandboxResult => _lastSandboxResult;
  SandboxStatus? get sandboxStatus => _sandboxStatus;
  String get sandboxLanguage => _sandboxLanguage;
  String get sandboxCode => _sandboxCode;
  bool get isSandboxRunning => _isSandboxRunning;
  List<String> get blockedAlerts => List.unmodifiable(_blockedAlerts);
  List<SandboxSessionRecord> get sandboxSessions => _sandboxSessions;
  List<TestResultRecord> get testResults => _testResults;
  Map<String, dynamic>? get lastSecuritySuite => _lastSecuritySuite;
  Map<String, dynamic>? get lastLatencyBenchmark => _lastLatencyBenchmark;
  Map<String, dynamic>? get lastStorageBenchmark => _lastStorageBenchmark;
  bool get isBenchmarkRunning => _isBenchmarkRunning;

  int get activeSidebarIndex => _activeSidebarIndex;
  bool get isSidebarVisible => _isSidebarVisible;
  bool get isCopilotVisible => _isCopilotVisible;
  bool get isTerminalVisible => _isTerminalVisible;
  String get activeTerminalTab => _activeTerminalTab;
  bool get isSandboxWindowOpen => _isSandboxWindowOpen;
  String get searchQuery => _searchQuery;

  Future<void> _init() async {
    await checkSystemStatus();
    await refreshFileTree();
    await fetchSandboxStatus();
    await refreshTelemetry();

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
    _workspacePath = health['workspace']?.toString() ?? '';
    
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

  void toggleSandboxWindow() {
    _isSandboxWindowOpen = !_isSandboxWindowOpen;
    notifyListeners();
  }

  void openSandboxWindow() {
    _isSandboxWindowOpen = true;
    notifyListeners();
  }

  void closeSandboxWindow() {
    _isSandboxWindowOpen = false;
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

  void _autoApplyCodeToEditor(ChatMessage aiMsg) {
    final text = aiMsg.content;

    // Detect bash / terminal command blocks
    final bashRegex = RegExp(r'```(?:bash|sh|shell|zsh)\n([\s\S]*?)```');
    final bashMatch = bashRegex.firstMatch(text);
    if (bashMatch != null && bashMatch.group(1) != null) {
      final cmd = bashMatch.group(1)!.trim();
      if (cmd.isNotEmpty) {
        aiMsg.terminalCommand = cmd;
      }
    }

    // Detect code blocks (excluding bash)
    final codeBlockRegex = RegExp(r'```(?:([a-zA-Z0-9_+#.-]+))?\n([\s\S]*?)```');
    final matches = codeBlockRegex.allMatches(text);

    String? codeToApply;
    for (final m in matches) {
      final lang = (m.group(1) ?? '').toLowerCase().trim();
      if (['bash', 'sh', 'shell', 'zsh'].contains(lang)) {
        continue;
      }
      final block = m.group(2)?.trim();
      if (block != null && block.isNotEmpty) {
        codeToApply = block;
        break;
      }
    }

    // Fallback if only untagged block exists and not bash
    if (codeToApply == null && matches.isNotEmpty) {
      final first = matches.first;
      final lang = (first.group(1) ?? '').toLowerCase().trim();
      if (!['bash', 'sh', 'shell', 'zsh'].contains(lang)) {
        codeToApply = first.group(2)?.trim();
      }
    }

    if (codeToApply != null && codeToApply.isNotEmpty) {
      if (activeTab != null) {
        activeTab!.previousContent = activeTab!.content;
        updateActiveTabContent(codeToApply);
        aiMsg.appliedFile = activeTab!.path;
        aiMsg.appliedCode = codeToApply;
        aiMsg.hasApplied = true;
        appendTerminalLog('[Agent] Changes applied to ${activeTab!.title} in editor.\n');
      } else if (_openTabs.isNotEmpty) {
        setActiveTab(0);
        activeTab!.previousContent = activeTab!.content;
        updateActiveTabContent(codeToApply);
        aiMsg.appliedFile = activeTab!.path;
        aiMsg.appliedCode = codeToApply;
        aiMsg.hasApplied = true;
        appendTerminalLog('[Agent] Changes applied to ${activeTab!.title} in editor.\n');
      } else {
        openFile('main.py', defaultContent: codeToApply);
        aiMsg.appliedFile = 'main.py';
        aiMsg.appliedCode = codeToApply;
        aiMsg.hasApplied = true;
        appendTerminalLog('[Agent] Created main.py and applied code in editor.\n');
      }
    }

    if (aiMsg.terminalCommand != null) {
      appendTerminalLog('[Agent] Command ready for terminal: ${aiMsg.terminalCommand}\n');
    }

    notifyListeners();
  }

  void revertActiveTab() {
    if (activeTab != null && activeTab!.previousContent != null) {
      final temp = activeTab!.content;
      activeTab!.content = activeTab!.previousContent!;
      activeTab!.previousContent = temp;
      activeTab!.isDirty = (activeTab!.content != activeTab!.originalContent);
      appendTerminalLog('[Agent] Reverted changes in ${activeTab!.title}.\n');
      notifyListeners();
    }
  }

  Future<void> runTerminalCommand(String command) async {
    if (_isExecuting || command.trim().isEmpty) return;
    _isExecuting = true;
    _isTerminalVisible = true;
    _activeTerminalTab = 'TERMINAL';
    appendTerminalLog('\$ $command\n');
    notifyListeners();

    final result = await BackendService.runCode(command: command);
    _recordBlockedAlerts(result.blockedActions);
    if (result.blockedActions.isNotEmpty) {
      for (final alert in result.blockedActions) {
        appendTerminalLog('[SANDBOX ALERT] $alert\n');
      }
    }
    if (result.stdout.isNotEmpty) {
      appendTerminalLog(result.stdout);
    }
    if (result.stderr.isNotEmpty) {
      appendTerminalLog('ERROR:\n${result.stderr}');
    }
    appendTerminalLog('[${result.backend} | startup ${result.startupMs}ms | total ${result.durationMs}ms] Process exited with code ${result.exitCode}.\n\n');
    _isExecuting = false;
    await refreshTelemetry();
    notifyListeners();
  }

  void _recordBlockedAlerts(List<String> alerts) {
    if (alerts.isEmpty) return;
    for (final a in alerts) {
      final entry = '[${DateTime.now().toIso8601String().substring(11, 19)}] $a';
      _blockedAlerts.insert(0, entry);
    }
    if (_blockedAlerts.length > 50) {
      _blockedAlerts.removeRange(50, _blockedAlerts.length);
    }
  }

  void clearBlockedAlerts() {
    _blockedAlerts.clear();
    notifyListeners();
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

    final aiMsg = ChatMessage(
      id: (DateTime.now().millisecondsSinceEpoch + 1).toString(),
      role: 'assistant',
      content: '',
      timestamp: DateTime.now(),
      model: _selectedModel,
    );

    _chatMessages.add(aiMsg);
    _isAIBusy = true;
    notifyListeners();

    try {
      final stream = BackendService.aiAgentStream(
        model: _selectedModel,
        messages: _chatMessages.sublist(0, _chatMessages.length - 1),
        activeFile: activeTab?.path,
        activeCode: activeTab?.content,
        openFiles: _openTabs.map((t) => t.path).toList(),
        terminalContext: _terminalLogs,
        contextLength: _autocompleteContextLength,
      );

      await for (final event in stream) {
        if (event.type == 'chunk' && event.chunk != null) {
          aiMsg.content += event.chunk!;
          notifyListeners();
        } else if (event.type == 'action_start') {
          final action = AgentAction(
            id: DateTime.now().millisecondsSinceEpoch.toString(),
            tool: event.tool ?? 'action',
            args: event.args ?? {},
            status: 'running',
          );
          aiMsg.actions.add(action);
          notifyListeners();
        } else if (event.type == 'action_result') {
          AgentAction? act;
          for (final a in aiMsg.actions.reversed) {
            if (a.tool == event.tool && a.status == 'running') {
              act = a;
              break;
            }
          }
          if (act == null) {
            act = AgentAction(
              id: DateTime.now().millisecondsSinceEpoch.toString(),
              tool: event.tool ?? 'action',
              args: event.args ?? {},
            );
            aiMsg.actions.add(act);
          }
          act.status = event.status ?? 'success';
          act.output = event.result != null ? jsonEncode(event.result) : null;

          // React to tool outcomes across the IDE
          final tool = (event.tool ?? '').toLowerCase();
          if (tool == 'create_file' || tool == 'modify_file' || tool == 'write_file') {
            final path = event.args?['path']?.toString() ?? event.args?['file']?.toString();
            await refreshFileTree();
            if (path != null) {
              CodeTab? existingTab;
              for (final t in _openTabs) {
                if (t.path == path) {
                  existingTab = t;
                  break;
                }
              }
              if (existingTab != null) {
                final newContent = await BackendService.readFile(path);
                existingTab.content = newContent;
                existingTab.originalContent = newContent;
                existingTab.isDirty = false;
              } else {
                await openFile(path);
              }
            }
          } else if (tool == 'create_folder' || tool == 'delete_file') {
            await refreshFileTree();
          }
          notifyListeners();
        } else if (event.type == 'action_log' && event.log != null) {
          appendTerminalLog(event.log!);
          _isTerminalVisible = true;
          _activeTerminalTab = 'TERMINAL';
          notifyListeners();
        } else if (event.type == 'error' && event.error != null) {
          aiMsg.content += '\n[Agent Error: ${event.error}]';
          notifyListeners();
        }
      }

      _autoApplyCodeToEditor(aiMsg);
    } catch (e) {
      aiMsg.content = 'AI Stream Error: $e';
    } finally {
      _isAIBusy = false;
      notifyListeners();
    }
  }

  Future<void> gitCommit(String message) async {
    if (message.trim().isEmpty) return;
    appendTerminalLog('--- Git Commit: "$message" ---\n');
    _isTerminalVisible = true;
    _activeTerminalTab = 'TERMINAL';
    notifyListeners();

    final res = await BackendService.gitCommit(message);
    if (res['output'] != null) {
      appendTerminalLog(res['output'] + '\n');
    }
    notifyListeners();
  }

  Future<void> gitPush() async {
    appendTerminalLog('--- Git Push to GitHub ---\n');
    _isTerminalVisible = true;
    _activeTerminalTab = 'TERMINAL';
    notifyListeners();

    final res = await BackendService.gitPush();
    if (res['output'] != null) {
      appendTerminalLog(res['output'] + '\n');
    }
    notifyListeners();
  }

  Future<void> setAutocompleteContextLength(int length) async {
    _autocompleteContextLength = length;
    notifyListeners();
    await BackendService.setContextLength(length);
    appendTerminalLog('Context Length set to $length tokens.\n');
  }

  Future<String> getAutocomplete(String prefix, {String? suffix}) async {
    if (prefix.trim().isEmpty) return '';
    return await BackendService.autocomplete(
      prefix: prefix,
      suffix: suffix,
      filePath: activeTab?.path,
      model: _selectedModel,
      contextLength: _autocompleteContextLength,
    );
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

    final aiMsg = ChatMessage(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      role: 'assistant',
      content: 'Refactored `${activeTab!.title}`${instruction != null && instruction.isNotEmpty ? " ($instruction)" : ""}.\n\n$refactored',
      timestamp: DateTime.now(),
      model: _selectedModel,
    );

    _chatMessages.add(aiMsg);
    _autoApplyCodeToEditor(aiMsg);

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
      lang = 'python';
    } else if (activeTab != null && (activeTab!.path.endsWith('.js') || activeTab!.path.endsWith('.mjs'))) {
      cmd = 'node ${activeTab!.path}';
      code = activeTab!.content;
      lang = 'javascript';
    } else if (activeTab != null && activeTab!.path.endsWith('.sh')) {
      cmd = 'sh ${activeTab!.path}';
      code = activeTab!.content;
      lang = 'shell';
    } else if (activeTab != null && activeTab!.path.endsWith('.dart')) {
      cmd = 'dart run ${activeTab!.path}';
      lang = 'dart';
    } else {
      code = activeTab?.content ?? 'print("Hello Aura AI")';
      cmd = 'python3';
      lang = 'python';
    }

    final result = await BackendService.runCode(command: cmd, code: code, language: lang);
    _recordBlockedAlerts(result.blockedActions);
    if (result.blockedActions.isNotEmpty) {
      for (final alert in result.blockedActions) {
        appendTerminalLog('[SANDBOX ALERT] $alert\n');
      }
    }
    if (result.stdout.isNotEmpty) {
      appendTerminalLog(result.stdout);
    }
    if (result.stderr.isNotEmpty) {
      appendTerminalLog('ERROR:\n${result.stderr}');
    }
    appendTerminalLog('[${result.backend} | startup ${result.startupMs}ms | total ${result.durationMs}ms] Process exited with code ${result.exitCode}.\n\n');

    _isExecuting = false;
    await refreshTelemetry();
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

  void setSandboxLanguage(String lang) {
    _sandboxLanguage = lang;
    notifyListeners();
  }

  void setSandboxCode(String code) {
    _sandboxCode = code;
    notifyListeners();
  }

  Future<void> fetchSandboxStatus() async {
    _sandboxStatus = await BackendService.getSandboxStatus();
    notifyListeners();
  }

  Future<void> runActiveInSandbox({String? customCode, String? customLang}) async {
    if (_isSandboxRunning) return;
    _isSandboxRunning = true;
    _isSandboxWindowOpen = true; // auto-open sandbox window when running
    notifyListeners();

    String lang = customLang ?? _sandboxLanguage;
    String code = customCode ?? '';

    if (code.isEmpty) {
      if (activeTab != null) {
        code = activeTab!.content;
        final pathLower = activeTab!.path.toLowerCase();
        if (pathLower.endsWith('.py')) {
          lang = 'python';
        } else if (pathLower.endsWith('.js') || pathLower.endsWith('.ts')) {
          lang = 'javascript';
        } else if (pathLower.endsWith('.html') || pathLower.endsWith('.htm')) {
          lang = 'html';
        } else if (pathLower.endsWith('.sh') || pathLower.endsWith('.bash')) {
          lang = 'shell';
        } else if (pathLower.endsWith('.c') || pathLower.endsWith('.cpp') || pathLower.endsWith('.h')) {
          lang = 'c';
        } else if (pathLower.endsWith('.dart')) {
          lang = 'dart';
        }
      } else if (_sandboxCode.isNotEmpty) {
        code = _sandboxCode;
      } else {
        code = lang == 'javascript'
            ? 'console.log("Hello from Aura Sandbox!");'
            : lang == 'html'
                ? '<h1>Hello from Aura Sandbox</h1>'
                : 'print("Hello from Aura Sandbox!")';
      }
    }

    _sandboxLanguage = lang;
    appendTerminalLog('[Sandbox] Executing $lang code in isolated sandbox...\n');

    final res = await BackendService.runInSandbox(
      code: code,
      language: lang,
    );

    _lastSandboxResult = res;
    _isSandboxRunning = false;
    _recordBlockedAlerts(res.blockedActions);
    if (res.blockedActions.isNotEmpty) {
      for (final alert in res.blockedActions) {
        appendTerminalLog('[SANDBOX ALERT] $alert\n');
      }
    }
    appendTerminalLog('[Sandbox:${res.backend}] Finished with status: ${res.status} (exit ${res.exitCode}, startup ${res.startupMs}ms, total ${res.durationMs}ms, ${res.memoryMb}MB)\n');
    await fetchSandboxStatus();
    await refreshTelemetry();
    notifyListeners();
  }

  Future<void> resetSandbox() async {
    final res = await BackendService.resetSandbox();
    _lastSandboxResult = null;
    appendTerminalLog('[Sandbox] Reset: ${res['message'] ?? 'Cleaned'}\n');
    await fetchSandboxStatus();
    notifyListeners();
  }

  Future<void> installSandboxPackage(String packageName, {String language = 'python'}) async {
    appendTerminalLog('[Shared Cache] Installing $packageName ($language) into CAS cache...\n');
    final res = await BackendService.installSandboxPackage(packageName, language: language);
    appendTerminalLog('[Shared Cache] ${res['stdout'] ?? res['stderr'] ?? res['message'] ?? 'Done'}\n');
    await fetchSandboxStatus();
    notifyListeners();
  }

  Future<void> refreshTelemetry() async {
    _sandboxSessions = await BackendService.fetchSandboxSessions(limit: 25);
    _testResults = await BackendService.fetchSandboxTests(limit: 50);
    notifyListeners();
  }

  Future<void> runSecurityTests() async {
    if (_isBenchmarkRunning) return;
    _isBenchmarkRunning = true;
    notifyListeners();

    final res = await BackendService.runSecurityBenchmarks();
    _lastSecuritySuite = res;
    appendTerminalLog('[Security Suite] Passed ${res['passed'] ?? 0}/${res['total'] ?? 0} threat tests (${res['backend'] ?? 'sandbox'}).\n');
    await refreshTelemetry();
    _isBenchmarkRunning = false;
    notifyListeners();
  }

  Future<void> runLatencyBenchmark({int runs = 50, String language = 'python'}) async {
    if (_isBenchmarkRunning) return;
    _isBenchmarkRunning = true;
    notifyListeners();

    final res = await BackendService.runLatencyBenchmark(runs: runs, language: language);
    _lastLatencyBenchmark = res;
    final mean = res['total_ms']?['mean'] ?? '?';
    appendTerminalLog('[Latency Benchmark] $runs runs ($language): mean=${mean}ms (target < 1000ms).\n');
    await refreshTelemetry();
    _isBenchmarkRunning = false;
    notifyListeners();
  }

  Future<void> runStorageBenchmark({int projectCount = 6}) async {
    if (_isBenchmarkRunning) return;
    _isBenchmarkRunning = true;
    notifyListeners();

    final res = await BackendService.runStorageBenchmark(projectCount: projectCount);
    _lastStorageBenchmark = res;
    appendTerminalLog('[Storage Benchmark] $projectCount projects: ${res['reduction_percent'] ?? 0}% storage saved (target >= 80%).\n');
    await refreshTelemetry();
    _isBenchmarkRunning = false;
    notifyListeners();
  }
}
