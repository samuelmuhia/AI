import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../providers/ide_provider.dart';
import '../theme/ide_theme.dart';

/// A floating, draggable sandbox popup window overlaid on the IDE.
class SandboxWindow extends StatefulWidget {
  const SandboxWindow({super.key});

  @override
  State<SandboxWindow> createState() => _SandboxWindowState();
}

class _SandboxWindowState extends State<SandboxWindow> with SingleTickerProviderStateMixin {
  Offset _position = const Offset(80, 80);
  final Size _size = const Size(680, 520);
  bool _isDragging = false;

  late final AnimationController _animController;
  late final Animation<double> _scaleAnim;
  late final Animation<double> _fadeAnim;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(vsync: this, duration: const Duration(milliseconds: 220));
    _scaleAnim = CurvedAnimation(parent: _animController, curve: Curves.easeOutBack);
    _fadeAnim = CurvedAnimation(parent: _animController, curve: Curves.easeOut);
    _animController.forward();
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<IdeProvider>();
    final screenSize = MediaQuery.of(context).size;

    final clampedX = _position.dx.clamp(0.0, screenSize.width - _size.width);
    final clampedY = _position.dy.clamp(0.0, screenSize.height - _size.height);

    return Positioned(
      left: clampedX,
      top: clampedY,
      child: FadeTransition(
        opacity: _fadeAnim,
        child: ScaleTransition(
          scale: _scaleAnim,
          alignment: Alignment.topLeft,
          child: Material(
            elevation: 24,
            borderRadius: BorderRadius.circular(12),
            color: Colors.transparent,
            child: Container(
              width: _size.width,
              height: _size.height,
              decoration: BoxDecoration(
                color: IdeTheme.bgDark,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: IdeTheme.accentEmerald.withValues(alpha: 0.45), width: 1.5),
                boxShadow: [
                  BoxShadow(
                    color: IdeTheme.accentEmerald.withValues(alpha: 0.15),
                    blurRadius: 40,
                    spreadRadius: 2,
                  ),
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.6),
                    blurRadius: 24,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Column(
                children: [
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onPanStart: (_) => setState(() => _isDragging = true),
                    onPanUpdate: (d) {
                      setState(() {
                        _position = Offset(
                          (_position.dx + d.delta.dx).clamp(0, screenSize.width - _size.width),
                          (_position.dy + d.delta.dy).clamp(0, screenSize.height - _size.height),
                        );
                      });
                    },
                    onPanEnd: (_) => setState(() => _isDragging = false),
                    child: _buildTitleBar(context, provider),
                  ),
                  Expanded(child: _SandboxContent(provider: provider, openUrl: _openUrl)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTitleBar(BuildContext context, IdeProvider provider) {
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: IdeTheme.bgSidebar,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
        border: Border(bottom: BorderSide(color: IdeTheme.accentEmerald.withValues(alpha: 0.3))),
      ),
      child: Row(
        children: [
          // Traffic-light dots
          GestureDetector(
            onTap: () => provider.closeSandboxWindow(),
            child: Container(width: 12, height: 12, decoration: const BoxDecoration(color: Color(0xFFFF5F57), shape: BoxShape.circle)),
          ),
          const SizedBox(width: 8),
          Container(width: 12, height: 12, decoration: const BoxDecoration(color: Color(0xFFFEBC2E), shape: BoxShape.circle)),
          const SizedBox(width: 8),
          Container(width: 12, height: 12, decoration: BoxDecoration(color: IdeTheme.accentEmerald.withValues(alpha: 0.8), shape: BoxShape.circle)),
          const SizedBox(width: 14),

          const Icon(Icons.science_outlined, size: 15, color: IdeTheme.accentEmerald),
          const SizedBox(width: 6),
          const Text('Sandbox', style: TextStyle(color: IdeTheme.textMain, fontSize: 13, fontWeight: FontWeight.bold)),
          Container(
            margin: const EdgeInsets.only(left: 8),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(color: IdeTheme.accentEmerald.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(4)),
            child: const Text('ISOLATED', style: TextStyle(color: IdeTheme.accentEmerald, fontSize: 9, fontWeight: FontWeight.bold)),
          ),

          const Spacer(),

          if (provider.lastSandboxResult != null) ...[
            _metricBadge('⚡ ${provider.lastSandboxResult!.durationMs}ms', IdeTheme.textMuted),
            const SizedBox(width: 4),
            _metricBadge('💾 ${provider.lastSandboxResult!.memoryMb}MB', IdeTheme.textMuted),
            const SizedBox(width: 4),
            _metricBadge(
              provider.lastSandboxResult!.exitCode == 0 ? '✓ exit 0' : '✗ exit ${provider.lastSandboxResult!.exitCode}',
              provider.lastSandboxResult!.exitCode == 0 ? IdeTheme.accentEmerald : IdeTheme.accentCrimson,
            ),
            const SizedBox(width: 10),
          ],

          Icon(_isDragging ? Icons.open_with : Icons.drag_indicator, size: 14, color: IdeTheme.textMuted),
          const SizedBox(width: 6),

          InkWell(
            onTap: () => provider.closeSandboxWindow(),
            borderRadius: BorderRadius.circular(4),
            child: const Padding(padding: EdgeInsets.all(4), child: Icon(Icons.close, size: 14, color: IdeTheme.textMuted)),
          ),
        ],
      ),
    );
  }

  Widget _metricBadge(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(3),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Text(label, style: TextStyle(fontSize: 10, color: color, fontWeight: FontWeight.w600, fontFamily: 'monospace')),
    );
  }

  void _openUrl(String url) {
    try {
      Process.run('xdg-open', [url]);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Opening $url in browser…'),
        duration: const Duration(seconds: 2),
        action: SnackBarAction(label: 'Copy URL', onPressed: () => Clipboard.setData(ClipboardData(text: url))),
      ));
    } catch (_) {
      Clipboard.setData(ClipboardData(text: url));
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Copied URL: $url'), duration: const Duration(seconds: 2)));
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Sandbox panel content
// ─────────────────────────────────────────────────────────────────────────────

class _SandboxContent extends StatelessWidget {
  final IdeProvider provider;
  final void Function(String url) openUrl;
  const _SandboxContent({required this.provider, required this.openUrl});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _buildToolbar(context),
        Expanded(child: _buildBody(context)),
      ],
    );
  }

  Widget _buildToolbar(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: IdeTheme.bgSidebar,
        border: Border(bottom: BorderSide(color: IdeTheme.borderDark)),
      ),
      child: Row(
        children: [
          _buildLanguageDropdown(),
          const SizedBox(width: 10),
          if (provider.lastSandboxResult?.previewUrl != null || provider.sandboxLanguage == 'html')
            _toolbarButton(
              icon: Icons.open_in_browser_rounded,
              label: 'Web Preview',
              color: IdeTheme.accentGold,
              onTap: () => openUrl(provider.lastSandboxResult?.previewUrl ?? 'http://localhost:8000/api/sandbox/preview/index.html'),
            ),
          const Spacer(),
          if (provider.isSandboxRunning) ...[
            const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 2, color: IdeTheme.accentEmerald)),
            const SizedBox(width: 8),
            const Text('Running…', style: TextStyle(color: IdeTheme.accentEmerald, fontSize: 11)),
            const SizedBox(width: 12),
          ],
          _toolbarButton(icon: Icons.refresh_rounded, label: 'Reset', color: IdeTheme.textMuted, onTap: () => provider.resetSandbox()),
          const SizedBox(width: 8),
          _toolbarButton(
            icon: Icons.play_arrow_rounded,
            label: 'Run',
            color: IdeTheme.accentEmerald,
            filled: true,
            onTap: provider.isSandboxRunning ? null : () => provider.runActiveInSandbox(),
          ),
        ],
      ),
    );
  }

  Widget _buildLanguageDropdown() {
    final languages = [
      {'id': 'python', 'label': 'Python 3'},
      {'id': 'javascript', 'label': 'Node.js (v22)'},
      {'id': 'html', 'label': 'HTML Web'},
      {'id': 'shell', 'label': 'Shell (Bash)'},
      {'id': 'c', 'label': 'C / C++ (GCC)'},
      {'id': 'dart', 'label': 'Dart'},
    ];
    return Container(
      height: 28,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(color: IdeTheme.bgCard, borderRadius: BorderRadius.circular(6), border: Border.all(color: IdeTheme.borderDark)),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: provider.sandboxLanguage,
          isDense: true,
          dropdownColor: IdeTheme.bgCard,
          icon: const Icon(Icons.arrow_drop_down, size: 16, color: IdeTheme.textMuted),
          style: const TextStyle(fontSize: 12, color: IdeTheme.textMain),
          onChanged: (val) { if (val != null) provider.setSandboxLanguage(val); },
          items: languages.map((lang) => DropdownMenuItem<String>(value: lang['id'], child: Text(lang['label']!, style: const TextStyle(fontSize: 12)))).toList(),
        ),
      ),
    );
  }

  Widget _toolbarButton({required IconData icon, required String label, required Color color, VoidCallback? onTap, bool filled = false}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: filled ? color.withValues(alpha: 0.2) : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: filled ? color.withValues(alpha: 0.5) : Colors.transparent),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 14, color: onTap == null ? color.withValues(alpha: 0.4) : color),
          const SizedBox(width: 5),
          Text(label, style: TextStyle(color: onTap == null ? color.withValues(alpha: 0.4) : color, fontSize: 11, fontWeight: FontWeight.w600)),
        ]),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (provider.isSandboxRunning) {
      return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
        const SizedBox(width: 36, height: 36, child: CircularProgressIndicator(strokeWidth: 2.5, color: IdeTheme.accentEmerald)),
        const SizedBox(height: 16),
        const Text('Executing in isolated sandbox…', style: TextStyle(fontSize: 13, color: IdeTheme.textMuted)),
        const SizedBox(height: 4),
        Text('(.aura_sandbox)', style: TextStyle(fontSize: 11, color: IdeTheme.textMuted.withValues(alpha: 0.5), fontFamily: 'monospace')),
      ]));
    }
    final res = provider.lastSandboxResult;
    if (res == null) return _buildEmptyState(context);
    return _buildResultView(context, res);
  }

  Widget _buildEmptyState(BuildContext context) {
    final status = provider.sandboxStatus;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.shield_outlined, size: 20, color: IdeTheme.accentEmerald),
          const SizedBox(width: 10),
          const Text('Aura Isolated Sandbox', style: TextStyle(color: IdeTheme.textMain, fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(color: IdeTheme.accentEmerald.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(4)),
            child: const Text('ACTIVE & ISOLATED', style: TextStyle(color: IdeTheme.accentEmerald, fontSize: 9, fontWeight: FontWeight.bold)),
          ),
          const Spacer(),
          if (status != null) Text('${status.sizeKb} KB · ${status.filesCount} files', style: const TextStyle(fontSize: 11, color: IdeTheme.textMuted)),
        ]),
        const SizedBox(height: 12),
        const Text(
          'A completely isolated runtime targeting .aura_sandbox/. Run scripts, install test packages, and preview web interfaces without polluting the workspace.',
          style: TextStyle(color: IdeTheme.textMuted, fontSize: 12, height: 1.5),
        ),
        const SizedBox(height: 20),
        Wrap(spacing: 8, runSpacing: 6, children: [
          _runtimeTag('Python 3.14', true),
          _runtimeTag('Node.js v22', true),
          _runtimeTag('GCC / C++', true),
          _runtimeTag('Dart 3.12', true),
          _runtimeTag('Static Web Preview', true),
        ]),
        const Spacer(),
        Row(children: [
          ElevatedButton.icon(
            onPressed: () => provider.runActiveInSandbox(),
            icon: const Icon(Icons.play_arrow_rounded, size: 16),
            label: const Text('Run Active File in Sandbox'),
            style: ElevatedButton.styleFrom(
              backgroundColor: IdeTheme.accentEmerald,
              foregroundColor: Colors.black,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              textStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
            ),
          ),
          const SizedBox(width: 12),
          OutlinedButton.icon(
            onPressed: () => openUrl('http://localhost:8000/api/sandbox/preview/index.html'),
            icon: const Icon(Icons.language, size: 16, color: IdeTheme.accentGold),
            label: const Text('Open Web Preview', style: TextStyle(fontSize: 12, color: IdeTheme.accentGold)),
            style: OutlinedButton.styleFrom(side: const BorderSide(color: IdeTheme.accentGold), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10)),
          ),
        ]),
      ]),
    );
  }

  Widget _buildResultView(BuildContext context, dynamic res) {
    return ListView(padding: const EdgeInsets.all(16), children: [
      if (res.previewUrl != null || res.language == 'html') ...[
        Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: IdeTheme.accentGold.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: IdeTheme.accentGold.withValues(alpha: 0.3)),
          ),
          child: Row(children: [
            const Icon(Icons.web, size: 18, color: IdeTheme.accentGold),
            const SizedBox(width: 10),
            const Expanded(child: Text('Live Web Preview generated in .aura_sandbox/web/index.html', style: TextStyle(color: IdeTheme.accentGold, fontSize: 12, fontWeight: FontWeight.w600))),
            InkWell(
              onTap: () => openUrl(res.previewUrl ?? 'http://localhost:8000/api/sandbox/preview/index.html'),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(color: IdeTheme.accentGold, borderRadius: BorderRadius.circular(5)),
                child: const Text('Open in Browser', style: TextStyle(color: Colors.black, fontSize: 11, fontWeight: FontWeight.bold)),
              ),
            ),
          ]),
        ),
      ],
      if (res.stdout.isNotEmpty)
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: IdeTheme.bgCard, borderRadius: BorderRadius.circular(6)),
          child: SelectableText(res.stdout, style: IdeTheme.monoStyle.copyWith(fontSize: 12, color: IdeTheme.textMain, height: 1.5)),
        ),
      if (res.stderr.isNotEmpty) ...[
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: IdeTheme.accentCrimson.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: IdeTheme.accentCrimson.withValues(alpha: 0.3)),
          ),
          child: SelectableText(res.stderr, style: IdeTheme.monoStyle.copyWith(fontSize: 12, color: IdeTheme.accentCrimson, height: 1.5)),
        ),
      ],
      if (res.stdout.isEmpty && res.stderr.isEmpty)
        Text('(Process completed with exit code ${res.exitCode} without console output)', style: const TextStyle(color: IdeTheme.textMuted, fontSize: 12, fontStyle: FontStyle.italic)),
    ]);
  }

  Widget _runtimeTag(String label, bool active) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: IdeTheme.bgCard, borderRadius: BorderRadius.circular(5), border: Border.all(color: IdeTheme.borderDark)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 7, height: 7, decoration: BoxDecoration(shape: BoxShape.circle, color: active ? IdeTheme.accentEmerald : IdeTheme.textMuted)),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(fontSize: 11, color: IdeTheme.textMuted)),
      ]),
    );
  }
}
