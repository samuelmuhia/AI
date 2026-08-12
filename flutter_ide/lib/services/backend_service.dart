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
}
