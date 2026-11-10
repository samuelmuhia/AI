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
  String? previousContent;
  bool isDirty;

  CodeTab({
    required this.path,
    required this.title,
    required this.content,
    required this.originalContent,
    this.previousContent,
    this.isDirty = false,
  });
}

class AgentAction {
  final String id;
  final String tool;
  final Map<String, dynamic> args;
  String status; // 'running', 'success', 'error'
  String? output;
  DateTime timestamp;

  AgentAction({
    required this.id,
    required this.tool,
    required this.args,
    this.status = 'running',
    this.output,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();

  factory AgentAction.fromJson(Map<String, dynamic> json) {
    return AgentAction(
      id: json['id'] ?? DateTime.now().millisecondsSinceEpoch.toString(),
      tool: json['tool'] ?? 'action',
      args: json['args'] is Map ? Map<String, dynamic>.from(json['args']) : {},
      status: json['status'] ?? 'success',
      output: json['output']?.toString() ?? json['result']?.toString(),
    );
  }
}

class AgentStreamEvent {
  final String type; // 'chunk', 'action_start', 'action_result', 'action_log', 'done', 'error'
  final String? chunk;
  final String? tool;
  final Map<String, dynamic>? args;
  final String? status;
  final dynamic result;
  final String? log;
  final String? error;
  final bool done;

  AgentStreamEvent({
    required this.type,
    this.chunk,
    this.tool,
    this.args,
    this.status,
    this.result,
    this.log,
    this.error,
    this.done = false,
  });

  factory AgentStreamEvent.fromJson(Map<String, dynamic> json) {
    return AgentStreamEvent(
      type: json['type'] ?? (json['chunk'] != null ? 'chunk' : (json['error'] != null ? 'error' : 'done')),
      chunk: json['chunk'] as String?,
      tool: json['tool'] as String?,
      args: json['args'] is Map ? Map<String, dynamic>.from(json['args']) : null,
      status: json['status'] as String?,
      result: json['result'],
      log: json['log'] as String?,
      error: json['error'] as String?,
      done: json['done'] == true,
    );
  }
}

class ChatMessage {
  final String id;
  final String role; // "user" or "assistant"
  String content;
  final DateTime timestamp;
  final String? model;
  String? appliedFile;
  String? appliedCode;
  String? terminalCommand;
  bool hasApplied;
  List<AgentAction> actions;

  ChatMessage({
    required this.id,
    required this.role,
    required this.content,
    required this.timestamp,
    this.model,
    this.appliedFile,
    this.appliedCode,
    this.terminalCommand,
    this.hasApplied = false,
    List<AgentAction>? actions,
  }) : actions = actions ?? [];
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

class SandboxResult {
  final String status;
  final int exitCode;
  final String stdout;
  final String stderr;
  final int durationMs;
  final double memoryMb;
  final String language;
  final List<String> artifacts;
  final String? previewUrl;

  SandboxResult({
    required this.status,
    required this.exitCode,
    required this.stdout,
    required this.stderr,
    required this.durationMs,
    required this.memoryMb,
    required this.language,
    this.artifacts = const [],
    this.previewUrl,
  });

  factory SandboxResult.fromJson(Map<String, dynamic> json) {
    return SandboxResult(
      status: json['status']?.toString() ?? 'unknown',
      exitCode: json['exit_code'] is int
          ? json['exit_code']
          : (json['exit_code'] as num?)?.toInt() ?? 0,
      stdout: json['stdout']?.toString() ?? '',
      stderr: json['stderr']?.toString() ?? '',
      durationMs: json['duration_ms'] is int
          ? json['duration_ms']
          : (json['duration_ms'] as num?)?.toInt() ?? 0,
      memoryMb: json['memory_mb'] is num
          ? (json['memory_mb'] as num).toDouble()
          : 0.0,
      language: json['language']?.toString() ?? 'python',
      artifacts: (json['artifacts'] as List?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      previewUrl: json['preview_url']?.toString(),
    );
  }
}

class SandboxStatus {
  final String status;
  final String sandboxDir;
  final double sizeKb;
  final int filesCount;
  final List<String> installedPackages;
  final Map<String, bool> runtimes;

  SandboxStatus({
    required this.status,
    required this.sandboxDir,
    required this.sizeKb,
    required this.filesCount,
    this.installedPackages = const [],
    this.runtimes = const {},
  });

  factory SandboxStatus.fromJson(Map<String, dynamic> json) {
    return SandboxStatus(
      status: json['status']?.toString() ?? 'inactive',
      sandboxDir: json['sandbox_dir']?.toString() ?? '',
      sizeKb: json['size_kb'] is num
          ? (json['size_kb'] as num).toDouble()
          : 0.0,
      filesCount: json['files_count'] is int
          ? json['files_count']
          : (json['files_count'] as num?)?.toInt() ?? 0,
      installedPackages: (json['installed_sandbox_packages'] as List?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      runtimes: (json['runtimes'] as Map?)?.map(
            (k, v) => MapEntry(k.toString(), v == true),
          ) ??
          {},
    );
  }
}

