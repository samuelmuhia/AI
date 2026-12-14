import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/ide_models.dart';

class BackendService {
  static const String baseUrl = 'http://localhost:8000/api';

  static Future<Map<String, dynamic>> checkHealth() async {
    try {
      final response = await http.get(Uri.parse('$baseUrl/health')).timeout(const Duration(seconds: 3));
      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      }
    } catch (_) {}
    return {'status': 'offline', 'ollama_status': 'offline', 'models': ['qwen2.5-coder', 'llama3']};
  }

  static Future<List<String>> fetchModels() async {
    try {
      final response = await http.get(Uri.parse('$baseUrl/models')).timeout(const Duration(seconds: 3));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return List<String>.from(data['models'] ?? []);
      }
    } catch (_) {}
    return ['qwen2.5-coder', 'llama3', 'codellama', 'deepseek-coder', 'mistral'];
  }

  static Future<List<FileNode>> fetchFileTree() async {
    try {
      final response = await http.get(Uri.parse('$baseUrl/files/tree')).timeout(const Duration(seconds: 5));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final list = data['tree'] as List? ?? [];
        return list.map((item) => FileNode.fromJson(item)).toList();
      }
    } catch (_) {}
    return [];
  }

  static Future<String> readFile(String path) async {
    try {
      final response = await http.get(Uri.parse('$baseUrl/files/read?path=${Uri.encodeComponent(path)}'));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data['content'] ?? '';
      }
    } catch (e) {
      return '// Error reading file: $e';
    }
    return '';
  }

  static Future<bool> writeFile(String path, String content) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/files/write'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'path': path, 'content': content}),
      );
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> createFile(String path, {bool isDirectory = false}) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/files/create'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'path': path, 'is_directory': isDirectory}),
      );
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> deleteFile(String path) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/files/delete'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'path': path}),
      );
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  static Future<ExecutionResult> runCode({required String command, String? code, String? language}) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/terminal/run'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'command': command,
          'code': code,
          'language': language ?? 'python',
        }),
      ).timeout(const Duration(seconds: 35));
      if (response.statusCode == 200) {
        return ExecutionResult.fromJson(jsonDecode(response.body));
      }
    } catch (e) {
      return ExecutionResult(status: 'error', exitCode: 1, stdout: '', stderr: 'Execution error: $e');
    }
    return ExecutionResult(status: 'error', exitCode: 1, stdout: '', stderr: 'Failed to communicate with execution server');
  }

  static Stream<AgentStreamEvent> aiAgentStream({
    required String model,
    required List<ChatMessage> messages,
    String? systemPrompt,
    String? activeFile,
    String? activeCode,
    List<String>? openFiles,
    String? terminalContext,
    int? contextLength,
  }) async* {
    final formattedMessages = messages
        .map((m) => {'role': m.role, 'content': m.content})
        .toList();

    final client = http.Client();
    try {
      final request = http.Request('POST', Uri.parse('$baseUrl/ai/chat/stream'));
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode({
        'model': model,
        'messages': formattedMessages,
        'system_prompt': systemPrompt,
        'active_file': activeFile,
        'active_code': activeCode,
        'open_files': openFiles,
        'terminal_context': terminalContext,
        'context_length': contextLength,
        'stream': true,
      });

      final response = await client.send(request);
      if (response.statusCode != 200) {
        yield AgentStreamEvent(type: 'error', error: 'HTTP ${response.statusCode}');
        return;
      }

      await for (final line in response.stream.transform(utf8.decoder).transform(const LineSplitter())) {
        final trimmed = line.trim();
        if (trimmed.isEmpty) continue;
        if (trimmed.startsWith('data: ')) {
          final jsonStr = trimmed.substring(6);
          try {
            final data = jsonDecode(jsonStr);
            yield AgentStreamEvent.fromJson(data);
            if (data['done'] == true) {
              break;
            }
          } catch (_) {}
        }
      }
    } catch (e) {
      yield AgentStreamEvent(type: 'error', error: e.toString());
    } finally {
      client.close();
    }
  }

  static Future<Map<String, dynamic>> fetchGitStatus() async {
    try {
      final response = await http.get(Uri.parse('$baseUrl/git/status')).timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      }
    } catch (_) {}
    return {'status': 'error', 'output': 'Failed to get git status'};
  }

  static Future<Map<String, dynamic>> gitCommit(String message, {List<String>? files}) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/git/commit'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'message': message, 'files': files}),
      ).timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      }
    } catch (e) {
      return {'status': 'error', 'output': e.toString()};
    }
    return {'status': 'error', 'output': 'Commit failed'};
  }

  static Future<Map<String, dynamic>> gitPush({String remote = 'origin'}) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/git/push'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'remote': remote}),
      ).timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      }
    } catch (e) {
      return {'status': 'error', 'output': e.toString()};
    }
    return {'status': 'error', 'output': 'Push failed'};
  }

  static Future<String> fetchGitDiff() async {
    try {
      final response = await http.get(Uri.parse('$baseUrl/git/diff')).timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data['output'] ?? '';
      }
    } catch (_) {}
    return '';
  }

  static Future<String> fetchGitLog() async {
    try {
      final response = await http.get(Uri.parse('$baseUrl/git/log')).timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data['log'] ?? '';
      }
    } catch (_) {}
    return '';
  }

  static Stream<String> aiChatStream({
    required String model,
    required List<ChatMessage> messages,
    String? systemPrompt,
    String? activeFile,
    String? activeCode,
    List<String>? openFiles,
    String? terminalContext,
    int? contextLength,
  }) async* {
    await for (final event in aiAgentStream(
      model: model,
      messages: messages,
      systemPrompt: systemPrompt,
      activeFile: activeFile,
      activeCode: activeCode,
      openFiles: openFiles,
      terminalContext: terminalContext,
      contextLength: contextLength,
    )) {
      if (event.chunk != null && event.chunk!.isNotEmpty) {
        yield event.chunk!;
      }
    }
  }

  static Future<String> aiChat({
    required String model,
    required List<ChatMessage> messages,
    String? systemPrompt,
    String? activeFile,
    String? activeCode,
    List<String>? openFiles,
    String? terminalContext,
  }) async {
    try {
      final formattedMessages = messages
          .map((m) => {'role': m.role, 'content': m.content})
          .toList();

      final response = await http.post(
        Uri.parse('$baseUrl/ai/chat'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'model': model,
          'messages': formattedMessages,
          'system_prompt': systemPrompt,
          'active_file': activeFile,
          'active_code': activeCode,
          'open_files': openFiles,
          'terminal_context': terminalContext,
        }),
      ).timeout(const Duration(seconds: 60));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data['content'] ?? 'No response received.';
      }
    } catch (e) {
      return 'AI Request Error: $e. Ensure Ollama service is running.';
    }
    return 'Unable to process AI request.';
  }

  static Future<String> aiExplainCode(String model, String code) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/ai/explain'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'model': model, 'code': code}),
      ).timeout(const Duration(seconds: 45));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data['content'] ?? '';
      }
    } catch (e) {
      return 'Explanation error: $e';
    }
    return '';
  }

  static Future<String> aiRefactorCode(String model, String code, {String? instruction}) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/ai/refactor'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'model': model, 'code': code, 'instruction': instruction ?? ''}),
      ).timeout(const Duration(seconds: 45));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data['content'] ?? '';
      }
    } catch (e) {
      return 'Refactor error: $e';
    }
    return '';
  }

  static Future<String> autocomplete({
    required String prefix,
    String? suffix,
    String? filePath,
    required String model,
    int? contextLength,
  }) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/ai/autocomplete'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'prefix': prefix,
          'suffix': suffix ?? '',
          'file_path': filePath,
          'model': model,
          'context_length': contextLength,
        }),
      ).timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data['completion'] ?? '';
      }
    } catch (_) {}
    return '';
  }

  static Future<bool> setContextLength(int length) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/config/context-length'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'context_length': length}),
      );
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  static Future<SandboxResult> runInSandbox({
    required String code,
    String language = 'python',
    String stdin = '',
    double timeout = 25.0,
  }) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/sandbox/run'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'code': code,
          'language': language,
          'stdin': stdin,
          'timeout': timeout,
        }),
      ).timeout(Duration(seconds: (timeout + 5).toInt()));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return SandboxResult.fromJson(data);
      } else {
        return SandboxResult(
          status: 'error',
          exitCode: 1,
          stdout: '',
          stderr: 'Server returned ${response.statusCode}: ${response.body}',
          durationMs: 0,
          memoryMb: 0.0,
          language: language,
        );
      }
    } catch (e) {
      return SandboxResult(
        status: 'error',
        exitCode: 1,
        stdout: '',
        stderr: 'Sandbox execution error: $e',
        durationMs: 0,
        memoryMb: 0.0,
        language: language,
      );
    }
  }

  static Future<Map<String, dynamic>> resetSandbox() async {
    try {
      final response = await http.post(Uri.parse('$baseUrl/sandbox/reset'));
      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      }
    } catch (e) {
      return {'status': 'error', 'error': e.toString()};
    }
    return {'status': 'error', 'error': 'Failed to reset sandbox'};
  }

  static Future<SandboxStatus?> getSandboxStatus() async {
    try {
      final response = await http.get(Uri.parse('$baseUrl/sandbox/status')).timeout(const Duration(seconds: 4));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return SandboxStatus.fromJson(data);
      }
    } catch (_) {}
    return null;
  }

  static Future<Map<String, dynamic>> installSandboxPackage(String packageName, {String language = 'python'}) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/sandbox/install'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'package_name': packageName,
          'language': language,
        }),
      ).timeout(const Duration(seconds: 60));
      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      }
    } catch (e) {
      return {'status': 'error', 'error': e.toString()};
    }
    return {'status': 'error', 'error': 'Failed to install sandbox package'};
  }

  static Future<Map<String, dynamic>> runSecurityBenchmarks() async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/sandbox/benchmarks/security'),
      ).timeout(const Duration(seconds: 60));
      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      }
    } catch (e) {
      return {'error': e.toString()};
    }
    return {'error': 'Failed to run security benchmarks'};
  }

  static Future<Map<String, dynamic>> runLatencyBenchmark({int runs = 50, String language = 'python'}) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/sandbox/benchmarks/latency'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'runs': runs, 'language': language}),
      ).timeout(const Duration(seconds: 120));
      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      }
    } catch (e) {
      return {'error': e.toString()};
    }
    return {'error': 'Failed to run latency benchmark'};
  }

  static Future<Map<String, dynamic>> runStorageBenchmark({int projectCount = 6}) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/sandbox/benchmarks/storage'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'project_count': projectCount}),
      ).timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      }
    } catch (e) {
      return {'error': e.toString()};
    }
    return {'error': 'Failed to run storage benchmark'};
  }

  static Future<List<SandboxSessionRecord>> fetchSandboxSessions({int limit = 30}) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/sandbox/sessions?limit=$limit'),
      ).timeout(const Duration(seconds: 5));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final list = data['sessions'] as List? ?? [];
        return list.map((e) => SandboxSessionRecord.fromJson(e)).toList();
      }
    } catch (_) {}
    return [];
  }

  static Future<List<TestResultRecord>> fetchSandboxTests({int limit = 50}) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/sandbox/tests?limit=$limit'),
      ).timeout(const Duration(seconds: 5));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final list = data['results'] as List? ?? [];
        return list.map((e) => TestResultRecord.fromJson(e)).toList();
      }
    } catch (_) {}
    return [];
  }
}

