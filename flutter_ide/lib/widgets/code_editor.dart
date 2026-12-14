import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../providers/ide_provider.dart';
import '../theme/ide_theme.dart';

class CodeEditor extends StatefulWidget {
  const CodeEditor({super.key});

  @override
  State<CodeEditor> createState() => _CodeEditorState();
}

class _CodeEditorState extends State<CodeEditor> {
  final TextEditingController _textController = TextEditingController();
  String? _currentPath;
  int _cursorLine = 1;
  int _cursorCol = 1;

  @override
  void initState() {
    super.initState();
    _textController.addListener(_updateCursorPosition);
  }

  void _updateCursorPosition() {
    final text = _textController.text;
    final selection = _textController.selection;
    if (selection.isValid && selection.baseOffset >= 0 && selection.baseOffset <= text.length) {
      final sub = text.substring(0, selection.baseOffset);
      final lines = sub.split('\n');
      setState(() {
        _cursorLine = lines.length;
        _cursorCol = lines.last.length + 1;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<IdeProvider>();
    final activeTab = provider.activeTab;

    if (activeTab != null) {
      if (activeTab.path != _currentPath) {
        _currentPath = activeTab.path;
        _textController.text = activeTab.content;
      } else if (_textController.text != activeTab.content) {
        final currentSelection = _textController.selection;
        _textController.text = activeTab.content;
        if (currentSelection.isValid && currentSelection.baseOffset <= activeTab.content.length) {
          _textController.selection = currentSelection;
        }
      }
    }

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyS, control: true): () => provider.saveActiveTab(),
      },
      child: Container(
        color: IdeTheme.bgEditor,
        child: Column(
          children: [
          // Tab Bar
          Container(
            height: 38,
            color: IdeTheme.bgDark,
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            child: Row(
              children: [
                Expanded(
                  child: ListView.builder(
                    scrollDirection: Axis.horizontal,
                    itemCount: provider.openTabs.length,
                    itemBuilder: (ctx, index) {
                      final tab = provider.openTabs[index];
                      final isActive = index == provider.activeTabIndex;
                      return InkWell(
                        onTap: () => provider.setActiveTab(index),
                        child: Container(
                          margin: const EdgeInsets.only(right: 4),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: isActive ? IdeTheme.bgEditor : IdeTheme.bgSidebar,
                            borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                            border: Border.all(color: isActive ? IdeTheme.borderDark : Colors.transparent),
                          ),
                          child: Row(
                            children: [
                              _getFileTabIcon(tab.title),
                              const SizedBox(width: 6),
                              Text(
                                tab.title + (tab.isDirty ? ' *' : ''),
                                style: TextStyle(
                                  fontSize: 12,
                                  color: isActive ? IdeTheme.textMain : IdeTheme.textMuted,
                                  fontWeight: isActive ? FontWeight.w600 : FontWeight.normal,
                                ),
                              ),
                              const SizedBox(width: 8),
                              InkWell(
                                onTap: () => provider.closeTab(index),
                                child: const Icon(Icons.close, size: 12, color: IdeTheme.textMuted),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                // Tab Actions: Save, Run in Sandbox, AI Explain, New File
                if (activeTab != null) ...[
                  IconButton(
                    icon: Icon(
                      Icons.save_outlined,
                      size: 14,
                      color: activeTab.isDirty ? IdeTheme.accentGold : IdeTheme.textMuted,
                    ),
                    tooltip: 'Save File (Ctrl+S)',
                    onPressed: () => provider.saveActiveTab(),
                  ),
                  IconButton(
                    icon: const Icon(Icons.play_circle_outline, size: 15, color: IdeTheme.accentEmerald),
                    tooltip: 'Run Active File in Sandbox',
                    onPressed: provider.isSandboxRunning ? null : () => provider.runActiveInSandbox(),
                  ),
                ],
                IconButton(
                  icon: const Icon(Icons.add, size: 14, color: IdeTheme.textMuted),
                  tooltip: 'New File',
                  onPressed: () => provider.openFile('untitled.py', defaultContent: '# New script\n'),
                ),
                IconButton(
                  icon: const Icon(Icons.auto_awesome, size: 14, color: IdeTheme.accentGold),
                  tooltip: 'Explain Active File with Ollama AI',
                  onPressed: () => provider.aiExplainSelectedCode(),
                ),
                const SizedBox(width: 4),
              ],
            ),
          ),

          // Code Text Area with Line Numbers
          Expanded(
            child: activeTab == null
                ? const Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.code_off, size: 42, color: IdeTheme.borderDark),
                        SizedBox(height: 10),
                        Text('Select a file to edit', style: TextStyle(color: IdeTheme.textMuted, fontSize: 13)),
                      ],
                    ),
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Line Numbers Gutter
                      Container(
                        width: 42,
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        color: IdeTheme.bgEditor,
                        child: ListView.builder(
                          itemCount: '\n'.allMatches(_textController.text).length + 1,
                          itemBuilder: (ctx, idx) => Text(
                            '${idx + 1}',
                            textAlign: TextAlign.right,
                            style: const TextStyle(fontSize: 12, color: IdeTheme.textSubtle, height: 1.5),
                          ),
                        ),
                      ),
                      const VerticalDivider(width: 1, color: IdeTheme.borderDark),

                      // Code Text Area
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          child: TextField(
                            controller: _textController,
                            maxLines: null,
                            expands: true,
                            keyboardType: TextInputType.multiline,
                            style: IdeTheme.monoStyle,
                            decoration: const InputDecoration(
                              border: InputBorder.none,
                              isDense: true,
                            ),
                            onChanged: (val) => provider.updateActiveTabContent(val),
                          ),
                        ),
                      ),
                    ],
                  ),
          ),

          // Antigravity Status Bar & Breadcrumb Row
          Container(
            height: 24,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: const BoxDecoration(
              color: IdeTheme.bgDark,
              border: Border(top: BorderSide(color: IdeTheme.borderDark, width: 1)),
            ),
            child: Row(
              children: [
                const Icon(Icons.folder_open, size: 12, color: IdeTheme.textMuted),
                const SizedBox(width: 4),
                Text(
                  activeTab != null ? 'My Project > ${activeTab.path.replaceAll('/', ' > ')}' : 'My Project',
                  style: const TextStyle(fontSize: 11, color: IdeTheme.textMuted),
                ),
                const Spacer(),
                Text('Ln $_cursorLine, Col $_cursorCol', style: const TextStyle(fontSize: 11, color: IdeTheme.textMuted)),
                const SizedBox(width: 12),
                const Text('UTF-8', style: TextStyle(fontSize: 11, color: IdeTheme.textMuted)),
                const SizedBox(width: 12),
                PopupMenuButton<int>(
                  color: IdeTheme.bgCard,
                  tooltip: 'Context Length for Autocomplete & AI',
                  onSelected: (val) => provider.setAutocompleteContextLength(val),
                  itemBuilder: (ctx) => [
                    const PopupMenuItem(value: 2048, child: Text('2K Context (2,048 tokens)', style: TextStyle(fontSize: 11, color: IdeTheme.textMain))),
                    const PopupMenuItem(value: 4096, child: Text('4K Context (4,096 tokens)', style: TextStyle(fontSize: 11, color: IdeTheme.textMain))),
                    const PopupMenuItem(value: 8192, child: Text('8K Context (8,192 tokens)', style: TextStyle(fontSize: 11, color: IdeTheme.textMain))),
                    const PopupMenuItem(value: 16384, child: Text('16K Context (16,384 tokens)', style: TextStyle(fontSize: 11, color: IdeTheme.textMain))),
                    const PopupMenuItem(value: 32768, child: Text('32K Context (32,768 tokens)', style: TextStyle(fontSize: 11, color: IdeTheme.textMain))),
                  ],
                  child: Row(
                    children: [
                      const Icon(Icons.bolt, size: 12, color: IdeTheme.accentBlue),
                      const SizedBox(width: 3),
                      Text('${provider.autocompleteContextLength ~/ 1024}K Ctx', style: const TextStyle(fontSize: 11, color: IdeTheme.accentBlue, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Text(_getLanguageMode(activeTab?.path), style: const TextStyle(fontSize: 11, color: IdeTheme.accentGold, fontWeight: FontWeight.bold)),
                const SizedBox(width: 12),
                InkWell(
                  onTap: () => provider.toggleTerminal(),
                  child: const Row(
                    children: [
                      Icon(Icons.terminal, size: 12, color: IdeTheme.accentEmerald),
                      SizedBox(width: 4),
                      Text('Terminal', style: TextStyle(fontSize: 11, color: IdeTheme.accentEmerald)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
    );
  }

  String _getLanguageMode(String? path) {
    if (path == null) return 'Plain Text';
    if (path.endsWith('.py')) return 'Python';
    if (path.endsWith('.dart')) return 'Dart';
    if (path.endsWith('.tsx') || path.endsWith('.ts')) return 'TypeScript';
    if (path.endsWith('.js')) return 'JavaScript';
    if (path.endsWith('.md')) return 'Markdown';
    if (path.endsWith('.json')) return 'JSON';
    return 'Text';
  }

  Widget _getFileTabIcon(String filename) {
    final lower = filename.toLowerCase();
    if (lower.endsWith('.tsx') || lower.endsWith('.ts') || lower.endsWith('.jsx')) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
        decoration: BoxDecoration(color: const Color(0xFF3178C6), borderRadius: BorderRadius.circular(3)),
        child: const Text('TS', style: TextStyle(color: Colors.white, fontSize: 8, fontWeight: FontWeight.bold)),
      );
    }
    if (lower.endsWith('.rs')) {
      return const Icon(Icons.settings, size: 13, color: IdeTheme.accentGold);
    }
    if (lower.endsWith('.toml')) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
        decoration: BoxDecoration(color: Colors.redAccent, borderRadius: BorderRadius.circular(3)),
        child: const Text('T', style: TextStyle(color: Colors.white, fontSize: 8, fontWeight: FontWeight.bold)),
      );
    }
    return const Icon(Icons.code, size: 13, color: IdeTheme.textMuted);
  }
}
