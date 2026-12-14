import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/ide_provider.dart';
import '../theme/ide_theme.dart';

class TerminalPanel extends StatefulWidget {
  const TerminalPanel({super.key});

  @override
  State<TerminalPanel> createState() => _TerminalPanelState();
}

class _TerminalPanelState extends State<TerminalPanel> {
  final TextEditingController _cmdController = TextEditingController();
  final FocusNode _cmdFocus = FocusNode();

  @override
  void dispose() {
    _cmdController.dispose();
    _cmdFocus.dispose();
    super.dispose();
  }

  void _submitCommand(IdeProvider provider) {
    final cmd = _cmdController.text.trim();
    if (cmd.isEmpty || provider.isExecuting) return;
    _cmdController.clear();
    provider.runTerminalCommand(cmd);
    _cmdFocus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<IdeProvider>();
    final backendLabel = provider.sandboxStatus?.isolationBackend ?? 'sandbox';

    return Container(
      height: 188,
      decoration: const BoxDecoration(
        color: IdeTheme.bgDark,
        border: Border(top: BorderSide(color: IdeTheme.borderDark, width: 1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Tabs & Control Buttons
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            color: IdeTheme.bgSidebar,
            child: Row(
              children: [
                _buildTabButton(context, provider, 'TERMINAL', Icons.terminal),
                const SizedBox(width: 6),
                _buildTabButton(context, provider, 'OUTPUT', Icons.output),
                const SizedBox(width: 6),
                _buildTabButton(
                  context,
                  provider,
                  'BLOCKED',
                  Icons.shield_outlined,
                  badgeCount: provider.blockedAlerts.length,
                ),
                const SizedBox(width: 10),

                if (provider.isExecuting)
                  _buildStatusChip('Running in $backendLabel...', IdeTheme.accentEmerald, showSpinner: true),
                if (provider.isSandboxRunning)
                  _buildStatusChip('Sandbox Running...', IdeTheme.accentGold, showSpinner: true),

                const Spacer(),

                // Sandbox pop-out shortcut
                InkWell(
                  onTap: () => provider.toggleSandboxWindow(),
                  child: Tooltip(
                    message: 'Open Sandbox & Benchmarks Window',
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      margin: const EdgeInsets.only(right: 6),
                      decoration: BoxDecoration(
                        color: IdeTheme.accentEmerald.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: IdeTheme.accentEmerald.withValues(alpha: 0.35)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.science_outlined, size: 12, color: IdeTheme.accentEmerald),
                          const SizedBox(width: 4),
                          Text('Sandbox ($backendLabel)', style: const TextStyle(color: IdeTheme.accentEmerald, fontSize: 10, fontWeight: FontWeight.bold)),
                          const SizedBox(width: 4),
                          const Icon(Icons.open_in_new, size: 11, color: IdeTheme.accentEmerald),
                        ],
                      ),
                    ),
                  ),
                ),
                // Run Active Code
                InkWell(
                  onTap: provider.isExecuting ? null : () => provider.runActiveCode(),
                  child: const Tooltip(
                    message: 'Run Active File in Sandbox Terminal',
                    child: Padding(
                      padding: EdgeInsets.all(4.0),
                      child: Icon(Icons.play_arrow_rounded, size: 16, color: IdeTheme.accentEmerald),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                InkWell(
                  onTap: () {
                    if (provider.activeTerminalTab == 'BLOCKED') {
                      provider.clearBlockedAlerts();
                    } else {
                      provider.clearTerminal();
                    }
                  },
                  child: const Tooltip(
                    message: 'Clear Output',
                    child: Padding(
                      padding: EdgeInsets.all(4.0),
                      child: Icon(Icons.block, size: 14, color: IdeTheme.textMuted),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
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

          // Log Output Area
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: SingleChildScrollView(
                reverse: true,
                child: SelectableText(
                  _getTabContent(provider),
                  style: IdeTheme.monoStyle.copyWith(
                    fontSize: 12,
                    color: provider.activeTerminalTab == 'BLOCKED' && provider.blockedAlerts.isNotEmpty
                        ? IdeTheme.accentCrimson
                        : IdeTheme.textMain,
                  ),
                ),
              ),
            ),
          ),

          // Interactive Sandboxed Shell Command Input (FR1, FR3)
          Container(
            height: 30,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: const BoxDecoration(
              color: IdeTheme.bgSidebar,
              border: Border(top: BorderSide(color: IdeTheme.borderDark, width: 1)),
            ),
            child: Row(
              children: [
                Text(
                  'sandbox:\$ ',
                  style: IdeTheme.monoStyle.copyWith(fontSize: 11, color: IdeTheme.accentEmerald, fontWeight: FontWeight.bold),
                ),
                Expanded(
                  child: TextField(
                    controller: _cmdController,
                    focusNode: _cmdFocus,
                    style: IdeTheme.monoStyle.copyWith(fontSize: 11, color: IdeTheme.textMain),
                    decoration: const InputDecoration(
                      hintText: 'Run command inside temporary sandbox (e.g. python3 --version, node -v, ls)...',
                      hintStyle: TextStyle(color: IdeTheme.textSubtle, fontSize: 11),
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(vertical: 6),
                    ),
                    onSubmitted: (_) => _submitCommand(provider),
                  ),
                ),
                InkWell(
                  onTap: provider.isExecuting ? null : () => _submitCommand(provider),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    child: Icon(
                      Icons.keyboard_return,
                      size: 14,
                      color: provider.isExecuting ? IdeTheme.textSubtle : IdeTheme.accentEmerald,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabButton(BuildContext context, IdeProvider provider, String name, IconData icon, {int badgeCount = 0}) {
    final isActive = provider.activeTerminalTab == name;
    final activeColor = name == 'BLOCKED' ? IdeTheme.accentCrimson : IdeTheme.accentGold;

    return InkWell(
      onTap: () => provider.setActiveTerminalTab(name),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: isActive ? activeColor : Colors.transparent, width: 2)),
        ),
        child: Row(
          children: [
            Icon(icon, size: 12, color: isActive ? activeColor : IdeTheme.textMuted),
            const SizedBox(width: 4),
            Text(
              name,
              style: TextStyle(
                fontSize: 11,
                fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
                color: isActive ? IdeTheme.textMain : IdeTheme.textMuted,
              ),
            ),
            if (badgeCount > 0) ...[
              const SizedBox(width: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                decoration: BoxDecoration(
                  color: IdeTheme.accentCrimson.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '$badgeCount',
                  style: const TextStyle(fontSize: 9, color: IdeTheme.accentCrimson, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildStatusChip(String label, Color color, {bool showSpinner = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showSpinner) ...[
            SizedBox(width: 8, height: 8, child: CircularProgressIndicator(strokeWidth: 1.5, color: color)),
            const SizedBox(width: 5),
          ],
          Text(label, style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  String _getTabContent(IdeProvider provider) {
    switch (provider.activeTerminalTab) {
      case 'OUTPUT':
        final status = provider.sandboxStatus;
        return '--- DevEx Sandbox Engine Telemetry ---\n'
            'Backend connected: ${provider.isBackendConnected ? "Online (http://localhost:8000)" : "Offline"}\n'
            'Ollama status: ${provider.isOllamaOnline ? "Online (http://localhost:11434)" : "Offline"}\n'
            'Isolation backend: ${status?.isolationBackend ?? "unknown"}\n'
            'Workspace mount: ${status?.workspaceMount ?? provider.workspacePath}\n'
            'Shared cache mount: ${status?.cacheMount ?? "not mounted"}\n';
      case 'BLOCKED':
        if (provider.blockedAlerts.isEmpty) {
          return 'No blocked-action alerts recorded yet. Security blocks (network, read-only rootfs, SSH/secrets, seccomp, cgroups) will appear here.\n';
        }
        return provider.blockedAlerts.join('\n');
      default:
        return provider.terminalLogs;
    }
  }
}
