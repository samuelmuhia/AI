import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/ide_models.dart';
import '../providers/ide_provider.dart';
import '../theme/ide_theme.dart';

class AICopilotPanel extends StatefulWidget {
  const AICopilotPanel({super.key});

  @override
  State<AICopilotPanel> createState() => _AICopilotPanelState();
}

class _AICopilotPanelState extends State<AICopilotPanel> {
  final TextEditingController _promptController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  final Set<String> _expandedCodeMessages = {};

  @override
  void dispose() {
    _scrollController.dispose();
    _promptController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
      }
    });
  }

  Widget _buildAssistantMessage(BuildContext context, IdeProvider provider, ChatMessage msg, bool isStreaming) {
    final text = msg.content;

    if (isStreaming && text.isEmpty) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            width: 12,
            height: 12,
            child: CircularProgressIndicator(strokeWidth: 2, color: IdeTheme.accentGold),
          ),
          const SizedBox(width: 8),
          Text(
            'Thinking & preparing changes...',
            style: TextStyle(
              fontSize: 12,
              color: IdeTheme.textMuted.withValues(alpha: 0.8),
              fontStyle: FontStyle.italic,
            ),
          ),
        ],
      );
    }

    // Extract commentary outside code blocks so code is not dumped in chat
    final codeBlockRegex = RegExp(r'```(?:[a-zA-Z0-9_+#.-]+)?\n([\s\S]*?)```');
    String commentary = text.replaceAll(codeBlockRegex, '').trim();

    final hasUnclosedCodeBlock = isStreaming && text.contains('```') && !text.endsWith('```');
    if (hasUnclosedCodeBlock) {
      final beforeUnclosed = text.split('```').first.trim();
      commentary = beforeUnclosed.isNotEmpty ? beforeUnclosed : '';
    }

    final isCodeExpanded = _expandedCodeMessages.contains(msg.id);
    final hasAppliedCode = msg.hasApplied || (msg.appliedCode != null && msg.appliedCode!.isNotEmpty);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (commentary.isNotEmpty) ...[
          SelectableText(
            isStreaming ? '$commentary ▌' : commentary,
            style: const TextStyle(fontSize: 12, color: IdeTheme.textMain, height: 1.4),
          ),
          const SizedBox(height: 8),
        ] else if (!hasAppliedCode && msg.terminalCommand == null) ...[
          SelectableText(
            isStreaming ? '$text ▌' : text,
            style: const TextStyle(fontSize: 12, color: IdeTheme.textMain, height: 1.4),
          ),
        ],

        // Streaming indicator while agent is streaming code into editor
        if (isStreaming && hasUnclosedCodeBlock) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: IdeTheme.bgDark,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: IdeTheme.accentGold.withValues(alpha: 0.3)),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 10,
                  height: 10,
                  child: CircularProgressIndicator(strokeWidth: 1.5, color: IdeTheme.accentGold),
                ),
                SizedBox(width: 8),
                Text(
                  'Applying changes to editor...',
                  style: TextStyle(fontSize: 11, color: IdeTheme.accentGold, fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],

        // Agent Autonomous Actions Stepper
        if (msg.actions.isNotEmpty) ...[
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: IdeTheme.bgDark,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: IdeTheme.accentBlue.withValues(alpha: 0.3)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.bolt, size: 14, color: IdeTheme.accentBlue),
                    const SizedBox(width: 6),
                    Text(
                      'Agent Actions (${msg.actions.length})',
                      style: const TextStyle(
                        fontSize: 11,
                        color: IdeTheme.accentBlue,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ...msg.actions.map((act) => _buildActionItem(context, provider, act)),
              ],
            ),
          ),
        ],

        // Applied to Editor Action Card
        if (hasAppliedCode) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: IdeTheme.bgDark,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: IdeTheme.accentEmerald.withValues(alpha: 0.4)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.check_circle_rounded, size: 14, color: IdeTheme.accentEmerald),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Changes applied to ${msg.appliedFile?.split('/').last ?? 'editor'}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: IdeTheme.accentEmerald,
                          fontWeight: FontWeight.bold,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    InkWell(
                      onTap: provider.isExecuting ? null : () => provider.runActiveCode(),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: IdeTheme.accentEmerald.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: IdeTheme.accentEmerald.withValues(alpha: 0.4)),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.play_arrow_rounded, size: 12, color: IdeTheme.accentEmerald),
                            SizedBox(width: 4),
                            Text('Run Terminal', style: TextStyle(fontSize: 10, color: IdeTheme.accentEmerald, fontWeight: FontWeight.bold)),
                          ],
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: () => provider.saveActiveTab(),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: IdeTheme.bgCard,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: IdeTheme.borderDark),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.save_outlined, size: 12, color: IdeTheme.textMuted),
                            SizedBox(width: 4),
                            Text('Save', style: TextStyle(fontSize: 10, color: IdeTheme.textMain)),
                          ],
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: () => provider.revertActiveTab(),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: IdeTheme.bgCard,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: IdeTheme.borderDark),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.undo_rounded, size: 12, color: IdeTheme.textMuted),
                            SizedBox(width: 4),
                            Text('Revert', style: TextStyle(fontSize: 10, color: IdeTheme.textMuted)),
                          ],
                        ),
                      ),
                    ),
                    if (msg.appliedCode != null && msg.appliedCode!.isNotEmpty)
                      InkWell(
                        onTap: () {
                          setState(() {
                            if (isCodeExpanded) {
                              _expandedCodeMessages.remove(msg.id);
                            } else {
                              _expandedCodeMessages.add(msg.id);
                            }
                          });
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: IdeTheme.bgCard,
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: IdeTheme.borderDark),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(isCodeExpanded ? Icons.expand_less : Icons.expand_more, size: 12, color: IdeTheme.textMuted),
                              const SizedBox(width: 4),
                              Text(isCodeExpanded ? 'Hide Code' : 'View Code', style: const TextStyle(fontSize: 10, color: IdeTheme.textMuted)),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
                if (isCodeExpanded && msg.appliedCode != null) ...[
                  const SizedBox(height: 8),
                  Container(
                    constraints: const BoxConstraints(maxHeight: 180),
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: IdeTheme.bgEditor,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: IdeTheme.borderDark),
                    ),
                    child: SingleChildScrollView(
                      child: SelectableText(
                        msg.appliedCode!,
                        style: IdeTheme.monoStyle.copyWith(fontSize: 10),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],

        // Terminal Command Action Card
        if (msg.terminalCommand != null) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: IdeTheme.bgDark,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: IdeTheme.accentGold.withValues(alpha: 0.4)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.terminal, size: 14, color: IdeTheme.accentGold),
                    const SizedBox(width: 6),
                    const Text(
                      'Terminal Command',
                      style: TextStyle(fontSize: 11, color: IdeTheme.accentGold, fontWeight: FontWeight.bold),
                    ),
                    const Spacer(),
                    InkWell(
                      onTap: provider.isExecuting ? null : () => provider.runTerminalCommand(msg.terminalCommand!),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: IdeTheme.accentGold.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: IdeTheme.accentGold.withValues(alpha: 0.5)),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.play_arrow_rounded, size: 12, color: IdeTheme.accentGold),
                            SizedBox(width: 4),
                            Text('Run in Terminal', style: TextStyle(fontSize: 10, color: IdeTheme.accentGold, fontWeight: FontWeight.bold)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: IdeTheme.bgEditor,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: SelectableText(
                    '\$ ${msg.terminalCommand!}',
                    style: IdeTheme.monoStyle.copyWith(fontSize: 10, color: IdeTheme.textMain),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildActionItem(BuildContext context, IdeProvider provider, AgentAction act) {
    IconData icon;
    Color iconColor;
    String label;
    Widget? actionButton;

    final tool = act.tool.toLowerCase();
    switch (tool) {
      case 'create_file':
      case 'write_file':
      case 'modify_file':
        final path = act.args['path']?.toString() ?? act.args['file']?.toString() ?? 'file';
        icon = (tool == 'modify_file') ? Icons.edit_note : Icons.note_add_outlined;
        iconColor = IdeTheme.accentEmerald;
        label = '${tool == 'create_file' ? "Created" : "Updated"} $path';
        actionButton = InkWell(
          onTap: () => provider.openFile(path),
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            child: Text('Open', style: TextStyle(fontSize: 10, color: IdeTheme.accentBlue, fontWeight: FontWeight.bold)),
          ),
        );
        break;

      case 'create_folder':
        final path = act.args['path']?.toString() ?? 'folder';
        icon = Icons.create_new_folder_outlined;
        iconColor = IdeTheme.accentGold;
        label = 'Created folder $path';
        break;

      case 'delete_file':
        final path = act.args['path']?.toString() ?? 'file';
        icon = Icons.delete_outline;
        iconColor = Colors.redAccent;
        label = 'Deleted $path';
        break;

      case 'install_package':
        final pkg = act.args['package_name']?.toString() ?? 'package';
        final type = act.args['package_type']?.toString() ?? 'python';
        icon = Icons.inventory_2_outlined;
        iconColor = IdeTheme.accentPurple;
        label = 'Installed $pkg ($type)';
        break;

      case 'run_command':
        final cmd = act.args['command']?.toString() ?? '';
        icon = Icons.terminal;
        iconColor = IdeTheme.accentGold;
        label = '\$ $cmd';
        actionButton = InkWell(
          onTap: () => provider.setActiveTerminalTab('TERMINAL'),
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            child: Text('Terminal', style: TextStyle(fontSize: 10, color: IdeTheme.accentGold, fontWeight: FontWeight.bold)),
          ),
        );
        break;

      case 'git_commit':
        final msg = act.args['message']?.toString() ?? 'commit';
        icon = Icons.commit;
        iconColor = IdeTheme.accentEmerald;
        label = 'Committed "$msg"';
        actionButton = InkWell(
          onTap: () => provider.gitPush(),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: IdeTheme.accentEmerald.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: IdeTheme.accentEmerald.withValues(alpha: 0.4)),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.cloud_upload_outlined, size: 10, color: IdeTheme.accentEmerald),
                SizedBox(width: 3),
                Text('Push', style: TextStyle(fontSize: 9, color: IdeTheme.accentEmerald, fontWeight: FontWeight.bold)),
              ],
            ),
          ),
        );
        break;

      case 'git_push':
        icon = Icons.cloud_done_outlined;
        iconColor = IdeTheme.accentCyan;
        label = 'Pushed to GitHub';
        break;

      case 'git_status':
        icon = Icons.insights;
        iconColor = IdeTheme.accentCyan;
        label = 'Git Status';
        break;

      default:
        icon = Icons.build_circle_outlined;
        iconColor = IdeTheme.textMuted;
        label = '${act.tool} executed';
        break;
    }

    final isRunning = act.status == 'running';
    final isError = act.status == 'error';

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: IdeTheme.bgCard,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: IdeTheme.borderDark),
      ),
      child: Row(
        children: [
          Icon(icon, size: 13, color: iconColor),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontSize: 11, color: IdeTheme.textMain),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (isRunning) ...[
            const SizedBox(
              width: 10,
              height: 10,
              child: CircularProgressIndicator(strokeWidth: 1.5, color: IdeTheme.accentGold),
            ),
          ] else if (isError) ...[
            const Icon(Icons.error_outline, size: 13, color: Colors.redAccent),
          ] else ...[
            const Icon(Icons.check_circle, size: 13, color: IdeTheme.accentEmerald),
          ],
          if (actionButton != null) ...[
            const SizedBox(width: 6),
            actionButton,
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<IdeProvider>();

    if (provider.isAIBusy) {
      _scrollToBottom();
    }

    return Container(
      width: 340,
      decoration: const BoxDecoration(
        color: IdeTheme.bgSidebar,
        border: Border(left: BorderSide(color: IdeTheme.borderDark, width: 1)),
      ),
      child: Column(
        children: [
          // Header Bar ("✳️ New Chat")
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: IdeTheme.borderDark)),
            ),
            child: Row(
              children: [
                const Icon(Icons.auto_awesome, size: 16, color: IdeTheme.accentGold),
                const SizedBox(width: 8),
                const Text(
                  'New Chat',
                  style: TextStyle(color: IdeTheme.textMain, fontWeight: FontWeight.bold, fontSize: 13),
                ),
                const Spacer(),
                if (provider.isAIBusy)
                  const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2, color: IdeTheme.accentGold),
                  ),
                const SizedBox(width: 8),
                const Icon(Icons.add, size: 16, color: IdeTheme.textMuted),
                const SizedBox(width: 8),
                const Icon(Icons.open_in_full, size: 14, color: IdeTheme.textMuted),
              ],
            ),
          ),

          // Main Chat Body (Empty state "✳️ Let's Talk" vs active messages)
          Expanded(
            child: provider.chatMessages.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.auto_awesome, size: 32, color: IdeTheme.accentGold),
                        const SizedBox(height: 12),
                        const Text(
                          "Let's Talk",
                          style: TextStyle(
                            color: IdeTheme.textMain,
                            fontSize: 22,
                            fontWeight: FontWeight.w400,
                            letterSpacing: 0.5,
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Ask AI to generate, refactor, or explain code',
                          style: TextStyle(color: IdeTheme.textMuted, fontSize: 12),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.all(12),
                    itemCount: provider.chatMessages.length,
                    itemBuilder: (ctx, idx) {
                      final msg = provider.chatMessages[idx];
                      final isUser = (msg.role == 'user');
                      final isStreamingAssistant = !isUser && provider.isAIBusy && idx == provider.chatMessages.length - 1;

                      return Align(
                        alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(12),
                          constraints: const BoxConstraints(maxWidth: 290),
                          decoration: BoxDecoration(
                            color: isUser ? IdeTheme.bgCard : IdeTheme.bgEditor,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: IdeTheme.borderDark),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    isUser ? Icons.person_outline : Icons.auto_awesome,
                                    size: 14,
                                    color: isUser ? IdeTheme.accentBlue : IdeTheme.accentGold,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    isUser ? 'You' : (msg.model ?? provider.selectedModel),
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: isUser ? IdeTheme.accentBlue : IdeTheme.accentGold,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              if (isUser)
                                SelectableText(
                                  msg.content,
                                  style: const TextStyle(fontSize: 12, color: IdeTheme.textMain, height: 1.4),
                                )
                              else
                                _buildAssistantMessage(context, provider, msg, isStreamingAssistant),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),

          // Bottom Floating Chat Input Box (Exact Vibe / Cursor Card Style)
          Container(
            margin: const EdgeInsets.all(12),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: IdeTheme.bgCard,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: IdeTheme.borderDark),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: _promptController,
                  style: const TextStyle(fontSize: 13, color: IdeTheme.textMain),
                  maxLines: 3,
                  minLines: 1,
                  decoration: const InputDecoration(
                    hintText: 'How can I help you today?',
                    hintStyle: TextStyle(color: IdeTheme.textMuted, fontSize: 13),
                    border: InputBorder.none,
                    isDense: true,
                  ),
                  onSubmitted: (val) {
                    if (val.isNotEmpty) {
                      provider.sendChatMessage(val);
                      _promptController.clear();
                    }
                  },
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    // Attachment Paperclip
                    const Icon(Icons.attach_file, size: 16, color: IdeTheme.textMuted),
                    const SizedBox(width: 8),

                    // Build Pill
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: IdeTheme.bgDark,
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: IdeTheme.borderDark),
                      ),
                      child: const Row(
                        children: [
                          Text('Build', style: TextStyle(color: IdeTheme.textMuted, fontSize: 11)),
                          SizedBox(width: 2),
                          Icon(Icons.keyboard_arrow_down, size: 12, color: IdeTheme.textMuted),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),

                    // Model Selector Dropdown Pill (Opus-4.5 style)
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: IdeTheme.bgDark,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: IdeTheme.borderDark),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            value: provider.models.contains(provider.selectedModel) ? provider.selectedModel : provider.models.firstOrNull,
                            dropdownColor: IdeTheme.bgCard,
                            isDense: true,
                            isExpanded: true,
                            icon: const Icon(Icons.keyboard_arrow_down, color: IdeTheme.textMuted, size: 12),
                            style: const TextStyle(color: IdeTheme.textMain, fontSize: 11),
                            items: provider.models.map((m) {
                              return DropdownMenuItem<String>(
                                value: m,
                                child: Row(
                                  children: [
                                    const Icon(Icons.auto_awesome, size: 10, color: IdeTheme.accentGold),
                                    const SizedBox(width: 4),
                                    Expanded(child: Text(m, overflow: TextOverflow.ellipsis)),
                                  ],
                                ),
                              );
                            }).toList(),
                            onChanged: (val) {
                              if (val != null) provider.selectModel(val);
                            },
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(width: 6),

                    // Circular Send Button ➔
                    InkWell(
                      onTap: () {
                        if (_promptController.text.isNotEmpty) {
                          provider.sendChatMessage(_promptController.text);
                          _promptController.clear();
                        }
                      },
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: const BoxDecoration(
                          color: IdeTheme.bgDark,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.arrow_upward, size: 14, color: IdeTheme.textMain),
                      ),
                    ),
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
