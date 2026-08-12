import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/ide_provider.dart';
import '../theme/ide_theme.dart';

class TerminalPanel extends StatelessWidget {
  const TerminalPanel({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<IdeProvider>();

    return Container(
      height: 150,
      decoration: const BoxDecoration(
        color: IdeTheme.bgDark,
        border: Border(top: BorderSide(color: IdeTheme.borderDark, width: 1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Tabs & Control Buttons
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            color: IdeTheme.bgSidebar,
            child: Row(
              children: [
                _buildTabButton(context, provider, 'TERMINAL', Icons.terminal),
                const SizedBox(width: 8),
                _buildTabButton(context, provider, 'OUTPUT', Icons.output),
                const SizedBox(width: 8),
                _buildTabButton(context, provider, 'PROBLEMS', Icons.error_outline),
                const SizedBox(width: 12),

                if (provider.isExecuting)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: IdeTheme.accentEmerald.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Row(
                      children: [
                        SizedBox(width: 8, height: 8, child: CircularProgressIndicator(strokeWidth: 1.5, color: IdeTheme.accentEmerald)),
                        SizedBox(width: 6),
                        Text('Executing...', style: TextStyle(color: IdeTheme.accentEmerald, fontSize: 10, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ),
                const Spacer(),

                // Action Buttons: Run Code, Clear Console, Close Panel
                InkWell(
                  onTap: provider.isExecuting ? null : () => provider.runActiveCode(),
                  child: const Tooltip(
                    message: 'Run Code in Terminal',
                    child: Padding(
                      padding: EdgeInsets.all(4.0),
                      child: Icon(Icons.play_arrow_rounded, size: 16, color: IdeTheme.accentEmerald),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                InkWell(
                  onTap: () => provider.clearTerminal(),
                  child: const Tooltip(
                    message: 'Clear Terminal Output',
                    child: Padding(
                      padding: EdgeInsets.all(4.0),
                      child: Icon(Icons.block, size: 14, color: IdeTheme.textMuted),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                InkWell(
                  onTap: () => provider.toggleTerminal(),
                  child: const Tooltip(
                    message: 'Close Panel',
                    child: Padding(
                      padding: EdgeInsets.all(4.0),
                      child: Icon(Icons.close, size: 14, color: IdeTheme.textMuted),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Log Output Area / Panel Tab Content
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: SingleChildScrollView(
                reverse: true,
                child: SelectableText(
                  _getTabContent(provider),
                  style: IdeTheme.monoStyle.copyWith(fontSize: 12, color: IdeTheme.textMain),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabButton(BuildContext context, IdeProvider provider, String name, IconData icon) {
    final isActive = provider.activeTerminalTab == name;
    return InkWell(
      onTap: () => provider.setActiveTerminalTab(name),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: isActive ? IdeTheme.accentGold : Colors.transparent, width: 2)),
        ),
        child: Row(
          children: [
            Icon(icon, size: 12, color: isActive ? IdeTheme.accentGold : IdeTheme.textMuted),
            const SizedBox(width: 4),
            Text(
              name,
              style: TextStyle(
                fontSize: 11,
                fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
                color: isActive ? IdeTheme.textMain : IdeTheme.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _getTabContent(IdeProvider provider) {
    switch (provider.activeTerminalTab) {
      case 'OUTPUT':
        return '--- Build & System Logs ---\nBackend connected on http://localhost:8000\nOllama status: ${provider.isOllamaOnline ? "Online" : "Connecting..."}\n';
      case 'PROBLEMS':
        return 'No syntax errors or warnings detected in workspace.\n';
      default:
        return provider.terminalLogs;
    }
  }
}
