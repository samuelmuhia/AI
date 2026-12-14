import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/ide_models.dart';
import '../providers/ide_provider.dart';
import '../theme/ide_theme.dart';

class FileExplorer extends StatelessWidget {
  const FileExplorer({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<IdeProvider>();

    if (!provider.isSidebarVisible) return const SizedBox.shrink();

    return Row(
      children: [
        // Far Left Activity Bar (Antigravity / VSCode Style)
        Container(
          width: 44,
          color: IdeTheme.bgActivityBar,
          child: Column(
            children: [
              const SizedBox(height: 8),
              _buildActivityIcon(context, 0, Icons.folder_outlined, 'Explorer'),
              _buildActivityIcon(context, 1, Icons.search, 'Search Files'),
              _buildActivityIcon(context, 2, Icons.alt_route, 'Source Control (Git)'),
              _buildActivityIcon(context, 3, Icons.bug_report_outlined, 'Run & Debug'),
              _buildActivityIcon(context, 4, Icons.shield_outlined, 'Sandbox & Security'),
              const Spacer(),
              InkWell(
                onTap: () => _showSettingsDialog(context),
                child: const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Icon(Icons.settings_outlined, size: 18, color: IdeTheme.textMuted),
                ),
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),

        // Sidebar Main Panel Body
        Container(
          width: 230,
          decoration: const BoxDecoration(
            border: Border(right: BorderSide(color: IdeTheme.borderDark, width: 1)),
          ),
          child: Material(
            color: IdeTheme.bgSidebar,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
              // Header Row
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Row(
                  children: [
                    Text(
                      _getSidebarTitle(provider.activeSidebarIndex),
                      style: const TextStyle(color: IdeTheme.textMain, fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                    const SizedBox(width: 4),
                    const Icon(Icons.keyboard_arrow_down, size: 16, color: IdeTheme.textMuted),
                    const Spacer(),
                    if (provider.activeSidebarIndex == 0) ...[
                      InkWell(
                        onTap: () => _showNewFileDialog(context, isDirectory: false),
                        child: const Icon(Icons.note_add_outlined, size: 15, color: IdeTheme.textMuted),
                      ),
                      const SizedBox(width: 8),
                      InkWell(
                        onTap: () => _showNewFileDialog(context, isDirectory: true),
                        child: const Icon(Icons.create_new_folder_outlined, size: 15, color: IdeTheme.textMuted),
                      ),
                      const SizedBox(width: 8),
                      InkWell(
                        onTap: () => provider.refreshFileTree(),
                        child: const Icon(Icons.refresh, size: 14, color: IdeTheme.textMuted),
                      ),
                    ],
                    const SizedBox(width: 8),
                    InkWell(
                      onTap: () => provider.toggleSidebar(),
                      child: const Icon(Icons.close, size: 14, color: IdeTheme.textMuted),
                    ),
                  ],
                ),
              ),

              // Active Sidebar View
              Expanded(
                child: _buildSidebarContent(context, provider),
              ),
            ],
          ),
        ),
      ),
    ],
  );
  }

  String _getSidebarTitle(int index) {
    switch (index) {
      case 1:
        return 'Search';
      case 2:
        return 'Source Control';
      case 3:
        return 'Run & Debug';
      case 4:
        return 'Sandbox';
      default:
        return 'Project';
    }
  }

  Widget _buildActivityIcon(BuildContext context, int index, IconData icon, String tooltip) {
    final provider = context.watch<IdeProvider>();
    final isActive = (provider.activeSidebarIndex == index && provider.isSidebarVisible);

    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: () => provider.setActiveSidebarIndex(index),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: isActive ? IdeTheme.bgCard : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
            border: isActive ? Border.all(color: IdeTheme.borderDark) : null,
          ),
          child: Icon(
            icon,
            size: 18,
            color: isActive ? IdeTheme.accentGold : IdeTheme.textMuted,
          ),
        ),
      ),
    );
  }

  Widget _buildSidebarContent(BuildContext context, IdeProvider provider) {
    switch (provider.activeSidebarIndex) {
      case 1:
        return _buildSearchView(context, provider);
      case 2:
        return _buildGitView(context, provider);
      case 3:
        return _buildDebugView(context, provider);
      case 4:
        return _buildExtensionsView(context, provider);
      default:
        return _buildFileTreeView(context, provider);
    }
  }

  Widget _buildFileTreeView(BuildContext context, IdeProvider provider) {
    if (provider.fileTree.isEmpty) {
      return const Center(
        child: Text('No files in workspace', style: TextStyle(color: IdeTheme.textMuted, fontSize: 12)),
      );
    }
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 6),
      children: provider.fileTree.map((node) => _buildNodeTile(context, node, 0)).toList(),
    );
  }

  Widget _buildNodeTile(BuildContext context, FileNode node, int depth) {
    final provider = context.read<IdeProvider>();
    final isSelected = (provider.activeTab?.path == node.path);

    if (node.isDirectory) {
      return Material(
        color: Colors.transparent,
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding: EdgeInsets.only(left: 4.0 + (depth * 10), right: 6),
            visualDensity: VisualDensity.compact,
            leading: const Icon(Icons.keyboard_arrow_right, size: 14, color: IdeTheme.textMuted),
            title: Row(
              children: [
                const Icon(Icons.folder_outlined, size: 15, color: IdeTheme.textMuted),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    node.name,
                    style: const TextStyle(fontSize: 12, color: IdeTheme.textMain),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            dense: true,
            children: (node.children ?? []).map((child) => _buildNodeTile(context, child, depth + 1)).toList(),
          ),
        ),
      );
    }

    return InkWell(
      onTap: () => provider.openFile(node.path),
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 1),
        padding: EdgeInsets.only(left: 18.0 + (depth * 10), top: 5, bottom: 5, right: 6),
        decoration: BoxDecoration(
          color: isSelected ? IdeTheme.bgCard : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          children: [
            _getFileIcon(node.name),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                node.name,
                style: TextStyle(
                  fontSize: 12,
                  color: isSelected ? IdeTheme.textMain : IdeTheme.textMuted,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            InkWell(
              onTap: () => provider.deleteFile(node.path),
              child: const Icon(Icons.close, size: 12, color: IdeTheme.textSubtle),
            ),
          ],
        ),
      ),
    );
  }

  List<FileNode> _flattenFiles(List<FileNode> nodes) {
    final out = <FileNode>[];
    for (final n in nodes) {
      if (n.isDirectory) {
        if (n.children != null) out.addAll(_flattenFiles(n.children!));
      } else {
        out.add(n);
      }
    }
    return out;
  }

  Widget _buildSearchView(BuildContext context, IdeProvider provider) {
    final allFiles = _flattenFiles(provider.fileTree);
    final query = provider.searchQuery.toLowerCase();
    final filtered = allFiles
        .where((f) => query.isEmpty || f.path.toLowerCase().contains(query))
        .toList();
    return Padding(
      padding: const EdgeInsets.all(10),
      child: Column(
        children: [
          TextField(
            style: const TextStyle(fontSize: 12, color: IdeTheme.textMain),
            decoration: InputDecoration(
              hintText: 'Search files...',
              hintStyle: const TextStyle(color: IdeTheme.textMuted, fontSize: 12),
              prefixIcon: const Icon(Icons.search, size: 14, color: IdeTheme.textMuted),
              filled: true,
              fillColor: IdeTheme.bgCard,
              contentPadding: const EdgeInsets.symmetric(vertical: 6),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: BorderSide.none),
            ),
            onChanged: (val) => provider.setSearchQuery(val),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: ListView(
              children: filtered
                  .map((f) => ListTile(
                        dense: true,
                        title: Text(f.name, style: const TextStyle(fontSize: 12, color: IdeTheme.textMain)),
                        subtitle: Text(f.path, style: const TextStyle(fontSize: 10, color: IdeTheme.textMuted), overflow: TextOverflow.ellipsis),
                        onTap: () => provider.openFile(f.path),
                      ))
                  .toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGitView(BuildContext context, IdeProvider provider) {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.alt_route, size: 14, color: IdeTheme.accentGold),
              SizedBox(width: 6),
              Text('Branch: main', style: TextStyle(fontSize: 12, color: IdeTheme.textMain, fontWeight: FontWeight.bold)),
            ],
          ),
          const SizedBox(height: 12),
          const Text('Changes:', style: TextStyle(fontSize: 11, color: IdeTheme.textMuted)),
          const SizedBox(height: 6),
          Expanded(
            child: ListView(
              children: provider.openTabs
                  .where((t) => t.isDirty)
                  .map((t) => ListTile(
                        dense: true,
                        leading: const Icon(Icons.edit, size: 12, color: IdeTheme.accentGold),
                        title: Text(t.title, style: const TextStyle(fontSize: 12, color: IdeTheme.textMain)),
                        subtitle: const Text('Modified', style: TextStyle(fontSize: 10, color: IdeTheme.textMuted)),
                      ))
                  .toList(),
            ),
          ),
          ElevatedButton(
            onPressed: () async {
              await provider.saveActiveTab();
              await provider.gitCommit('Update from Aura AI IDE');
            },
            style: ElevatedButton.styleFrom(backgroundColor: IdeTheme.accentGold, minimumSize: const Size.fromHeight(32)),
            child: const Text('Commit Changes', style: TextStyle(color: Colors.black, fontSize: 11, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Widget _buildDebugView(BuildContext context, IdeProvider provider) {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Run Configuration', style: TextStyle(fontSize: 12, color: IdeTheme.textMain, fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          ElevatedButton.icon(
            onPressed: () => provider.runActiveCode(),
            icon: const Icon(Icons.play_arrow, size: 14, color: Colors.black),
            label: const Text('Start Debugging', style: TextStyle(color: Colors.black, fontSize: 11, fontWeight: FontWeight.bold)),
            style: ElevatedButton.styleFrom(backgroundColor: IdeTheme.accentEmerald, minimumSize: const Size.fromHeight(32)),
          ),
        ],
      ),
    );
  }

  Widget _buildExtensionsView(BuildContext context, IdeProvider provider) {
    final status = provider.sandboxStatus;
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Built-in Runtimes (No 3rd-Party Extensions)', style: TextStyle(fontSize: 12, color: IdeTheme.textMain, fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          _buildExtItem('Python 3 Sandbox', status?.isolationBackend ?? 'isolated', true),
          _buildExtItem('Node.js Sandbox', status?.isolationBackend ?? 'isolated', true),
          _buildExtItem('Local Ollama AI', 'http://localhost:11434', provider.isOllamaOnline),
          const SizedBox(height: 10),
          ElevatedButton.icon(
            onPressed: () => provider.openSandboxWindow(),
            icon: const Icon(Icons.analytics_outlined, size: 14, color: Colors.black),
            label: const Text('Open Sandbox & Benchmarks', style: TextStyle(color: Colors.black, fontSize: 11, fontWeight: FontWeight.bold)),
            style: ElevatedButton.styleFrom(backgroundColor: IdeTheme.accentEmerald, minimumSize: const Size.fromHeight(32)),
          ),
        ],
      ),
    );
  }

  Widget _buildExtItem(String name, String ver, bool enabled) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(color: IdeTheme.bgCard, borderRadius: BorderRadius.circular(6)),
      child: Row(
        children: [
          Icon(Icons.extension, size: 14, color: enabled ? IdeTheme.accentBlue : IdeTheme.textMuted),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: const TextStyle(fontSize: 11, color: IdeTheme.textMain, fontWeight: FontWeight.bold)),
                Text(ver, style: const TextStyle(fontSize: 10, color: IdeTheme.textMuted)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _getFileIcon(String filename) {
    final lower = filename.toLowerCase();
    if (lower.endsWith('.tsx') || lower.endsWith('.ts') || lower.endsWith('.jsx') || lower.endsWith('.js')) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
        decoration: BoxDecoration(color: const Color(0xFF3178C6), borderRadius: BorderRadius.circular(3)),
        child: const Text('TS', style: TextStyle(color: Colors.white, fontSize: 8, fontWeight: FontWeight.bold)),
      );
    }
    if (lower.endsWith('.rs')) {
      return const Icon(Icons.settings, size: 14, color: IdeTheme.accentGold);
    }
    if (lower.endsWith('.toml')) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
        decoration: BoxDecoration(color: Colors.redAccent, borderRadius: BorderRadius.circular(3)),
        child: const Text('T', style: TextStyle(color: Colors.white, fontSize: 8, fontWeight: FontWeight.bold)),
      );
    }
    if (lower.endsWith('.md')) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
        decoration: BoxDecoration(color: IdeTheme.borderDark, borderRadius: BorderRadius.circular(3)),
        child: const Text('M↓', style: TextStyle(color: Colors.white, fontSize: 8, fontWeight: FontWeight.bold)),
      );
    }
    if (lower.endsWith('.py')) {
      return const Icon(Icons.code, size: 14, color: IdeTheme.accentBlue);
    }
    if (lower.endsWith('.dart')) {
      return const Icon(Icons.flutter_dash, size: 14, color: Colors.cyanAccent);
    }
    return const Icon(Icons.insert_drive_file_outlined, size: 14, color: IdeTheme.textMuted);
  }

  void _showNewFileDialog(BuildContext context, {required bool isDirectory}) {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: IdeTheme.bgCard,
        title: Text(isDirectory ? 'New Folder' : 'New File', style: const TextStyle(color: IdeTheme.textMain, fontSize: 14)),
        content: TextField(
          controller: controller,
          style: const TextStyle(color: IdeTheme.textMain, fontSize: 13),
          decoration: InputDecoration(
            hintText: isDirectory ? 'e.g. src' : 'e.g. main.py',
            hintStyle: const TextStyle(color: IdeTheme.textMuted),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel', style: TextStyle(color: IdeTheme.textMuted)),
          ),
          ElevatedButton(
            onPressed: () {
              if (controller.text.isNotEmpty) {
                context.read<IdeProvider>().createNewFile(controller.text.trim(), isDirectory: isDirectory);
                Navigator.pop(ctx);
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: IdeTheme.accentGold),
            child: const Text('Create', style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  void _showSettingsDialog(BuildContext context) {
    final provider = context.read<IdeProvider>();
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: IdeTheme.bgCard,
          title: const Text('IDE Settings', style: TextStyle(color: IdeTheme.textMain, fontSize: 14)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('• Backend: http://localhost:8000', style: TextStyle(color: IdeTheme.textMuted, fontSize: 12)),
              const SizedBox(height: 6),
              const Text('• Ollama: http://localhost:11434', style: TextStyle(color: IdeTheme.textMuted, fontSize: 12)),
              const SizedBox(height: 6),
              const Text('• Theme: Vibe / Antigravity Dark', style: TextStyle(color: IdeTheme.textMuted, fontSize: 12)),
              const SizedBox(height: 12),
              const Divider(color: IdeTheme.borderDark),
              const SizedBox(height: 6),
              const Text('AI Autocomplete Context Length:', style: TextStyle(color: IdeTheme.textMain, fontSize: 12, fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              DropdownButton<int>(
                value: provider.autocompleteContextLength,
                dropdownColor: IdeTheme.bgEditor,
                isExpanded: true,
                style: const TextStyle(color: IdeTheme.textMain, fontSize: 12),
                items: const [
                  DropdownMenuItem(value: 2048, child: Text('2,048 tokens (2K - Fast/Low Memory)')),
                  DropdownMenuItem(value: 4096, child: Text('4,096 tokens (4K - Balanced Default)')),
                  DropdownMenuItem(value: 8192, child: Text('8,192 tokens (8K - Deep Context)')),
                  DropdownMenuItem(value: 16384, child: Text('16,384 tokens (16K - Extended)')),
                  DropdownMenuItem(value: 32768, child: Text('32,768 tokens (32K - Maximum)')),
                ],
                onChanged: (val) {
                  if (val != null) {
                    provider.setAutocompleteContextLength(val);
                    setDialogState(() {});
                  }
                },
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close', style: TextStyle(color: IdeTheme.accentGold))),
          ],
        ),
      ),
    );
  }
}
