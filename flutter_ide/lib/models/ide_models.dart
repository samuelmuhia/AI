class FileNode {
  final String name;
  final String path;
  final bool isDirectory;
  final List<FileNode>? children;

  FileNode({
    required this.name,
    required this.path,
    required this.isDirectory,
    this.children,
  });

  factory FileNode.fromJson(Map<String, dynamic> json) {
    var rawChildren = json['children'] as List?;
    List<FileNode>? childNodes;
    if (rawChildren != null) {
      childNodes = rawChildren.map((c) => FileNode.fromJson(c)).toList();
    }
    return FileNode(
      name: json['name'] ?? '',
      path: json['path'] ?? '',
      isDirectory: json['is_directory'] ?? false,
      children: childNodes,
    );
  }
}

class CodeTab {
  final String path;
  final String title;
  String content;
  String originalContent;
  bool isDirty;

  CodeTab({
    required this.path,
    required this.title,
    required this.content,
    required this.originalContent,
    this.isDirty = false,
  });
}

class ChatMessage {
  final String id;
  final String role; // "user" or "assistant"
  final String content;
  final DateTime timestamp;
  final String? model;

  ChatMessage({
    required this.id,
    required this.role,
    required this.content,
    required this.timestamp,
    this.model,
  });
}

class ExecutionResult {
  final String status;
  final int exitCode;
  final String stdout;
  final String stderr;

  ExecutionResult({
    required this.status,
    required this.exitCode,
    required this.stdout,
    required this.stderr,
  });

  factory ExecutionResult.fromJson(Map<String, dynamic> json) {
    return ExecutionResult(
      status: json['status'] ?? 'unknown',
      exitCode: json['exit_code'] ?? 0,
      stdout: json['stdout'] ?? '',
      stderr: json['stderr'] ?? '',
    );
  }
}
