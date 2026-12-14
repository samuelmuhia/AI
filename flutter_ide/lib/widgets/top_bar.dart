import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/ide_provider.dart';
import '../theme/ide_theme.dart';

class TopBar extends StatelessWidget {
  const TopBar({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<IdeProvider>();

    return Container(
      height: 38,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: const BoxDecoration(
        color: IdeTheme.bgDark,
        border: Border(bottom: BorderSide(color: IdeTheme.borderDark, width: 1)),
      ),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  // App Logo / Aura IDE Pill
          Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(5),
            ),
            child: const Center(
              child: Icon(Icons.code, size: 14, color: Colors.black),
            ),
          ),
          const SizedBox(width: 8),
          const Text(
            'Aura',
            style: TextStyle(color: IdeTheme.textMain, fontWeight: FontWeight.bold, fontSize: 13),
          ),
          const SizedBox(width: 4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            decoration: BoxDecoration(
              color: IdeTheme.bgCard,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: IdeTheme.borderDark),
            ),
            child: const Text('IDE', style: TextStyle(color: IdeTheme.textMuted, fontSize: 10, fontWeight: FontWeight.bold)),
          ),
          const SizedBox(width: 10),

          // Project Pill Dropdown
          PopupMenuButton<String>(
            color: IdeTheme.bgCard,
            onSelected: (val) {
              if (val == 'refresh') provider.refreshFileTree();
            },
            itemBuilder: (ctx) => [
              const PopupMenuItem(value: 'refresh', child: Text('Refresh Workspace', style: TextStyle(fontSize: 12, color: IdeTheme.textMain))),
              PopupMenuItem(
                value: 'info',
                child: Text(
                  'Workspace: ${provider.workspacePath.isEmpty ? "Connected" : provider.workspacePath}',
                  style: const TextStyle(fontSize: 11, color: IdeTheme.textMuted),
                ),
              ),
            ],
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: IdeTheme.bgCard,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: IdeTheme.borderDark),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      color: IdeTheme.accentGold,
                      borderRadius: BorderRadius.circular(3),
                    ),
                    child: const Text('MP', style: TextStyle(color: Colors.black, fontSize: 9, fontWeight: FontWeight.bold)),
                  ),
                  const SizedBox(width: 6),
                  const Text('My Project', style: TextStyle(color: IdeTheme.textMain, fontSize: 12, fontWeight: FontWeight.w500)),
                  const SizedBox(width: 4),
                  const Icon(Icons.keyboard_arrow_down, size: 14, color: IdeTheme.textMuted),
                ],
              ),
            ),
          ),
          const SizedBox(width: 14),

          // Interactive Top Menu Bar Links
          _buildMenuItem(context, 'File', [
            PopupMenuItem(onTap: () => provider.openFile('main.py'), child: const Text('New File', style: TextStyle(fontSize: 12, color: IdeTheme.textMain))),
            PopupMenuItem(onTap: () => provider.saveActiveTab(), child: const Text('Save (Ctrl+S)', style: TextStyle(fontSize: 12, color: IdeTheme.textMain))),
            PopupMenuItem(onTap: () => provider.refreshFileTree(), child: const Text('Refresh Workspace', style: TextStyle(fontSize: 12, color: IdeTheme.textMain))),
          ]),
          _buildMenuItem(context, 'Edit', [
            PopupMenuItem(onTap: () => provider.clearTerminal(), child: const Text('Clear Console Output', style: TextStyle(fontSize: 12, color: IdeTheme.textMain))),
          ]),
          _buildMenuItem(context, 'View', [
            PopupMenuItem(onTap: () => provider.toggleSidebar(), child: const Text('Toggle Primary Sidebar', style: TextStyle(fontSize: 12, color: IdeTheme.textMain))),
            PopupMenuItem(onTap: () => provider.toggleTerminal(), child: const Text('Toggle Bottom Terminal', style: TextStyle(fontSize: 12, color: IdeTheme.textMain))),
            PopupMenuItem(onTap: () => provider.toggleCopilot(), child: const Text('Toggle AI Panel', style: TextStyle(fontSize: 12, color: IdeTheme.textMain))),
            PopupMenuItem(onTap: () => provider.toggleSandboxWindow(), child: const Row(children: [Icon(Icons.science_outlined, size: 14, color: IdeTheme.accentEmerald), SizedBox(width: 6), Text('Toggle Sandbox Window', style: TextStyle(fontSize: 12, color: IdeTheme.accentEmerald))])),
          ]),
          _buildMenuItem(context, 'Terminal', [
            PopupMenuItem(onTap: () => provider.toggleTerminal(), child: const Text('New Terminal', style: TextStyle(fontSize: 12, color: IdeTheme.textMain))),
            PopupMenuItem(onTap: () => provider.runActiveCode(), child: const Text('Run Task in Terminal', style: TextStyle(fontSize: 12, color: IdeTheme.textMain))),
          ]),
          _buildMenuItem(context, 'Run', [
            PopupMenuItem(onTap: () => provider.runActiveCode(), child: const Text('Start Debugging / Run', style: TextStyle(fontSize: 12, color: IdeTheme.textMain))),
            PopupMenuItem(onTap: () => provider.openSandboxWindow(), child: const Row(children: [Icon(Icons.science_outlined, size: 14, color: IdeTheme.accentEmerald), SizedBox(width: 6), Text('Open Sandbox Window', style: TextStyle(fontSize: 12, color: IdeTheme.accentEmerald))])),
            PopupMenuItem(onTap: () { provider.openSandboxWindow(); provider.runActiveInSandbox(); }, child: const Row(children: [Icon(Icons.play_arrow_rounded, size: 14, color: IdeTheme.accentEmerald), SizedBox(width: 6), Text('Run in Isolated Sandbox', style: TextStyle(fontSize: 12, color: IdeTheme.accentEmerald))])),
            PopupMenuItem(onTap: () => provider.resetSandbox(), child: const Text('Reset Sandbox Environment', style: TextStyle(fontSize: 12, color: IdeTheme.textMuted))),
          ]),
          _buildMenuItem(context, 'Git', [
            PopupMenuItem(onTap: () => provider.runTerminalCommand('git status'), child: const Text('Git Status', style: TextStyle(fontSize: 12, color: IdeTheme.textMain))),
            PopupMenuItem(onTap: () => provider.runTerminalCommand('git diff'), child: const Text('View Git Diff', style: TextStyle(fontSize: 12, color: IdeTheme.textMain))),
            PopupMenuItem(onTap: () => provider.gitCommit('Update from Aura IDE'), child: const Text('Commit All Changes', style: TextStyle(fontSize: 12, color: IdeTheme.textMain))),
            PopupMenuItem(onTap: () => provider.gitPush(), child: const Text('Push to GitHub (origin)', style: TextStyle(fontSize: 12, color: IdeTheme.accentEmerald))),
          ]),
          ...['Selection', 'Go', 'Developer', 'Help'].map((item) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 7),
                child: Text(item, style: const TextStyle(color: IdeTheme.textMuted, fontSize: 12)),
              )),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),

          // Right Layout Action Buttons (Matching Antigravity / Vibe controls)
          Row(
            children: [
              // Toggle Left Sidebar
              IconButton(
                icon: Icon(Icons.view_sidebar_outlined, size: 16, color: provider.isSidebarVisible ? IdeTheme.accentGold : IdeTheme.textMuted),
                tooltip: 'Toggle Left Sidebar',
                onPressed: () => provider.toggleSidebar(),
              ),
              // Toggle Bottom Terminal
              IconButton(
                icon: Icon(Icons.splitscreen, size: 16, color: provider.isTerminalVisible ? IdeTheme.accentGold : IdeTheme.textMuted),
                tooltip: 'Toggle Terminal Panel',
                onPressed: () => provider.toggleTerminal(),
              ),
              // Toggle Right AI Copilot
              IconButton(
                icon: Icon(Icons.vertical_split, size: 16, color: provider.isCopilotVisible ? IdeTheme.accentGold : IdeTheme.textMuted),
                tooltip: 'Toggle Right Copilot',
                onPressed: () => provider.toggleCopilot(),
              ),
              const SizedBox(width: 8),

              // Model Selector Pill
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: IdeTheme.bgCard,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: IdeTheme.borderDark),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: provider.models.contains(provider.selectedModel) ? provider.selectedModel : provider.models.firstOrNull,
                    dropdownColor: IdeTheme.bgCard,
                    isDense: true,
                    icon: const Icon(Icons.keyboard_arrow_down, color: IdeTheme.textMuted, size: 14),
                    style: const TextStyle(color: IdeTheme.textMain, fontSize: 11, fontWeight: FontWeight.w500),
                    items: provider.models.map((m) {
                      return DropdownMenuItem<String>(
                        value: m,
                        child: Row(
                          children: [
                            const Icon(Icons.tune, size: 12, color: IdeTheme.accentGold),
                            const SizedBox(width: 6),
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
              const SizedBox(width: 8),

              // Context Length Selector Pill
              PopupMenuButton<int>(
                color: IdeTheme.bgCard,
                tooltip: 'Set Context Length for Autocomplete & AI',
                onSelected: (val) => provider.setAutocompleteContextLength(val),
                itemBuilder: (ctx) => [
                  const PopupMenuItem(
                    value: 2048,
                    child: Text('2,048 tokens (2K - Fast/Low Memory)', style: TextStyle(fontSize: 11, color: IdeTheme.textMain)),
                  ),
                  const PopupMenuItem(
                    value: 4096,
                    child: Text('4,096 tokens (4K - Balanced)', style: TextStyle(fontSize: 11, color: IdeTheme.textMain)),
                  ),
                  const PopupMenuItem(
                    value: 8192,
                    child: Text('8,192 tokens (8K - Deep Context)', style: TextStyle(fontSize: 11, color: IdeTheme.textMain)),
                  ),
                  const PopupMenuItem(
                    value: 16384,
                    child: Text('16,384 tokens (16K - Extended)', style: TextStyle(fontSize: 11, color: IdeTheme.textMain)),
                  ),
                  const PopupMenuItem(
                    value: 32768,
                    child: Text('32,768 tokens (32K - Maximum)', style: TextStyle(fontSize: 11, color: IdeTheme.textMain)),
                  ),
                ],
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                  decoration: BoxDecoration(
                    color: IdeTheme.bgCard,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: IdeTheme.borderDark),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.memory, size: 12, color: IdeTheme.accentBlue),
                      const SizedBox(width: 5),
                      Text(
                        '${provider.autocompleteContextLength ~/ 1024}K Ctx',
                        style: const TextStyle(color: IdeTheme.textMain, fontSize: 11, fontWeight: FontWeight.w500),
                      ),
                      const SizedBox(width: 4),
                      const Icon(Icons.keyboard_arrow_down, size: 12, color: IdeTheme.textMuted),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),

              // Notifications
              IconButton(
                icon: const Icon(Icons.notifications_none, size: 16, color: IdeTheme.textMuted),
                tooltip: 'Notifications',
                onPressed: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('No new notifications'), duration: Duration(seconds: 1)),
                  );
                },
              ),

              // Green Play Run Code Button
              InkWell(
                onTap: provider.isExecuting ? null : () => provider.runActiveCode(),
                child: Tooltip(
                  message: 'Run in Terminal',
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    child: provider.isExecuting
                        ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: IdeTheme.accentEmerald))
                        : const Icon(Icons.play_arrow_rounded, size: 22, color: IdeTheme.accentEmerald),
                  ),
                ),
              ),

              const SizedBox(width: 2),

              // Run in Sandbox / Open Sandbox Window Button
              InkWell(
                onTap: () => provider.toggleSandboxWindow(),
                child: Tooltip(
                  message: 'Toggle Sandbox & Benchmarks Window (${provider.sandboxStatus?.isolationBackend ?? "isolated"})',
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                    decoration: BoxDecoration(
                      color: provider.isSandboxWindowOpen
                          ? IdeTheme.accentEmerald.withValues(alpha: 0.16)
                          : IdeTheme.bgCard,
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(
                        color: provider.isSandboxWindowOpen
                            ? IdeTheme.accentEmerald.withValues(alpha: 0.5)
                            : IdeTheme.borderDark,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        provider.isSandboxRunning
                            ? const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 2, color: IdeTheme.accentGold))
                            : Icon(
                                Icons.shield_outlined,
                                size: 14,
                                color: provider.isSandboxWindowOpen ? IdeTheme.accentEmerald : IdeTheme.accentGold,
                              ),
                        const SizedBox(width: 4),
                        Text(
                          provider.sandboxStatus?.isolationBackend ?? 'Sandbox',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: provider.isSandboxWindowOpen ? IdeTheme.accentEmerald : IdeTheme.textMain,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMenuItem(BuildContext context, String label, List<PopupMenuEntry<void>> items) {
    return PopupMenuButton<void>(
      color: IdeTheme.bgCard,
      itemBuilder: (ctx) => items,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 7),
        child: Text(label, style: const TextStyle(color: IdeTheme.textMuted, fontSize: 12)),
      ),
    );
  }
}
