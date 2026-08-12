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
          // App Logo / Vibe IDE Pill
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
            'Vibe',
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
              const PopupMenuItem(value: 'refresh', child: Text('⟳ Refresh Workspace', style: TextStyle(fontSize: 12, color: IdeTheme.textMain))),
              const PopupMenuItem(value: 'info', child: Text('📁 Workspace: /home/samuel/Desktop/AI', style: TextStyle(fontSize: 11, color: IdeTheme.textMuted))),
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
          ]),
          _buildMenuItem(context, 'Terminal', [
            PopupMenuItem(onTap: () => provider.toggleTerminal(), child: const Text('New Terminal', style: TextStyle(fontSize: 12, color: IdeTheme.textMain))),
            PopupMenuItem(onTap: () => provider.runActiveCode(), child: const Text('Run Task in Terminal', style: TextStyle(fontSize: 12, color: IdeTheme.textMain))),
          ]),
          _buildMenuItem(context, 'Run', [
            PopupMenuItem(onTap: () => provider.runActiveCode(), child: const Text('Start Debugging / Run', style: TextStyle(fontSize: 12, color: IdeTheme.textMain))),
          ]),
          ...['Selection', 'Go', 'Git', 'Developer', 'Help'].map((item) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 7),
                child: Text(item, style: const TextStyle(color: IdeTheme.textMuted, fontSize: 12)),
              )),

          const Spacer(),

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
              const SizedBox(width: 10),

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
                child: Container(
                  padding: const EdgeInsets.all(4),
                  child: provider.isExecuting
                      ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: IdeTheme.accentEmerald))
                      : const Icon(Icons.play_arrow_rounded, size: 22, color: IdeTheme.accentEmerald),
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
