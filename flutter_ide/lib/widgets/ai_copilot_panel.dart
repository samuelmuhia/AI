import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/ide_provider.dart';
import '../theme/ide_theme.dart';

class AICopilotPanel extends StatefulWidget {
  const AICopilotPanel({super.key});

  @override
  State<AICopilotPanel> createState() => _AICopilotPanelState();
}

class _AICopilotPanelState extends State<AICopilotPanel> {
  final TextEditingController _promptController = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<IdeProvider>();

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
                    padding: const EdgeInsets.all(12),
                    itemCount: provider.chatMessages.length,
                    itemBuilder: (ctx, idx) {
                      final msg = provider.chatMessages[idx];
                      final isUser = (msg.role == 'user');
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
                              SelectableText(
                                msg.content,
                                style: const TextStyle(fontSize: 12, color: IdeTheme.textMain, height: 1.4),
                              ),
                              if (!isUser) ...[
                                const SizedBox(height: 8),
                                InkWell(
                                  onTap: () {
                                    final text = msg.content;
                                    final codeBlockRegex = RegExp(r'```(?:\w+)?\n([\s\S]*?)```');
                                    final match = codeBlockRegex.firstMatch(text);
                                    final cleanCode = (match != null && match.group(1) != null) ? match.group(1)!.trim() : text;
                                    provider.updateActiveTabContent(cleanCode);
                                  },
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.system_update_alt, size: 12, color: IdeTheme.accentBlue),
                                      SizedBox(width: 4),
                                      Text('Applied to Editor', style: TextStyle(fontSize: 10, color: IdeTheme.accentBlue, fontWeight: FontWeight.bold)),
                                    ],
                                  ),
                                ),
                              ]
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
                    Container(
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
                          icon: const Icon(Icons.keyboard_arrow_down, color: IdeTheme.textMuted, size: 12),
                          style: const TextStyle(color: IdeTheme.textMain, fontSize: 11),
                          items: provider.models.map((m) {
                            return DropdownMenuItem<String>(
                              value: m,
                              child: Row(
                                children: [
                                  const Icon(Icons.auto_awesome, size: 10, color: IdeTheme.accentGold),
                                  const SizedBox(width: 4),
                                  Text(m),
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

                    const Spacer(),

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
