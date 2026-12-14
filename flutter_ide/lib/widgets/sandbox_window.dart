import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../models/ide_models.dart';
import '../providers/ide_provider.dart';
import '../theme/ide_theme.dart';

/// A floating, draggable sandbox & evaluation window overlaid on the IDE.
class SandboxWindow extends StatefulWidget {
  const SandboxWindow({super.key});

  @override
  State<SandboxWindow> createState() => _SandboxWindowState();
}

class _SandboxWindowState extends State<SandboxWindow> with SingleTickerProviderStateMixin {
  Offset _position = const Offset(70, 56);
  final Size _size = const Size(760, 560);
  bool _isDragging = false;
  int _activeTab = 0; // 0: Runner, 1: Shared Cache, 2: Security & Benchmarks

  late final AnimationController _animController;
  late final Animation<double> _scaleAnim;
  late final Animation<double> _fadeAnim;

  final TextEditingController _pkgController = TextEditingController();
  String _pkgRuntime = 'python';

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
    _pkgController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<IdeProvider>();
    final screenSize = MediaQuery.of(context).size;
    final winW = _size.width.clamp(360.0, screenSize.width - 20);
    final winH = _size.height.clamp(340.0, screenSize.height - 20);

    final clampedX = _position.dx.clamp(0.0, (screenSize.width - winW).clamp(0.0, double.infinity));
    final clampedY = _position.dy.clamp(0.0, (screenSize.height - winH).clamp(0.0, double.infinity));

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
              width: winW,
              height: winH,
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
                          (_position.dx + d.delta.dx).clamp(0.0, (screenSize.width - winW).clamp(0.0, double.infinity)),
                          (_position.dy + d.delta.dy).clamp(0.0, (screenSize.height - winH).clamp(0.0, double.infinity)),
                        );
                      });
                    },
                    onPanEnd: (_) => setState(() => _isDragging = false),
                    child: _buildTitleBar(context, provider),
                  ),
                  _buildWindowTabs(provider),
                  Expanded(child: _buildActiveTabBody(context, provider)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTitleBar(BuildContext context, IdeProvider provider) {
    final backend = provider.sandboxStatus?.isolationBackend ?? 'isolated';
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
          GestureDetector(
            onTap: () => provider.closeSandboxWindow(),
            child: Container(width: 12, height: 12, decoration: const BoxDecoration(color: Color(0xFFFF5F57), shape: BoxShape.circle)),
          ),
          const SizedBox(width: 8),
          Container(width: 12, height: 12, decoration: const BoxDecoration(color: Color(0xFFFEBC2E), shape: BoxShape.circle)),
          const SizedBox(width: 8),
          Container(width: 12, height: 12, decoration: BoxDecoration(color: IdeTheme.accentEmerald.withValues(alpha: 0.8), shape: BoxShape.circle)),
          const SizedBox(width: 14),

          const Icon(Icons.shield_outlined, size: 15, color: IdeTheme.accentEmerald),
          const SizedBox(width: 6),
          const Text('DevEx Sandbox Engine', style: TextStyle(color: IdeTheme.textMain, fontSize: 13, fontWeight: FontWeight.bold)),
          Container(
            margin: const EdgeInsets.only(left: 8),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(color: IdeTheme.accentEmerald.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(4)),
            child: Text(backend.toUpperCase(), style: const TextStyle(color: IdeTheme.accentEmerald, fontSize: 9, fontWeight: FontWeight.bold)),
          ),

          const Spacer(),

          if (provider.lastSandboxResult != null) ...[
            _metricBadge('startup ${provider.lastSandboxResult!.startupMs}ms', IdeTheme.accentBlue),
            const SizedBox(width: 4),
            _metricBadge('total ${provider.lastSandboxResult!.durationMs}ms', IdeTheme.textMuted),
            const SizedBox(width: 4),
            _metricBadge(
              provider.lastSandboxResult!.exitCode == 0 ? 'exit 0' : 'exit ${provider.lastSandboxResult!.exitCode}',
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

  Widget _buildWindowTabs(IdeProvider provider) {
    return Container(
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: const BoxDecoration(
        color: IdeTheme.bgSidebar,
        border: Border(bottom: BorderSide(color: IdeTheme.borderDark)),
      ),
      child: Row(
        children: [
          _tabItem(0, 'Runner & Alerts', Icons.play_circle_outline, badge: provider.blockedAlerts.length),
          const SizedBox(width: 8),
          _tabItem(1, 'Shared Cache (FR7)', Icons.inventory_2_outlined),
          const SizedBox(width: 8),
          _tabItem(2, 'Security & Benchmarks (FR10)', Icons.analytics_outlined),
        ],
      ),
    );
  }

  Widget _tabItem(int idx, String label, IconData icon, {int badge = 0}) {
    final active = _activeTab == idx;
    return InkWell(
      onTap: () => setState(() => _activeTab = idx),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: active ? IdeTheme.accentEmerald : Colors.transparent, width: 2)),
        ),
        child: Row(
          children: [
            Icon(icon, size: 13, color: active ? IdeTheme.accentEmerald : IdeTheme.textMuted),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: active ? FontWeight.bold : FontWeight.normal,
                color: active ? IdeTheme.textMain : IdeTheme.textMuted,
              ),
            ),
            if (badge > 0) ...[
              const SizedBox(width: 5),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                decoration: BoxDecoration(color: IdeTheme.accentCrimson.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(6)),
                child: Text('$badge', style: const TextStyle(fontSize: 9, color: IdeTheme.accentCrimson, fontWeight: FontWeight.bold)),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildActiveTabBody(BuildContext context, IdeProvider provider) {
    switch (_activeTab) {
      case 1:
        return _buildCacheTab(context, provider);
      case 2:
        return _buildBenchmarksTab(context, provider);
      default:
        return _SandboxRunnerView(provider: provider, openUrl: _openUrl);
    }
  }

  Widget _buildCacheTab(BuildContext context, IdeProvider provider) {
    final status = provider.sandboxStatus;
    final cache = status?.sharedCache ?? {};
    final pyPkgs = (cache['python_packages'] as List?)?.map((e) => e.toString()).toList() ?? [];
    final nodePkgs = (cache['node_packages'] as List?)?.map((e) => e.toString()).toList() ?? [];

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.layers_outlined, size: 18, color: IdeTheme.accentBlue),
              const SizedBox(width: 8),
              const Text('Shared Content-Addressable Package Cache', style: TextStyle(color: IdeTheme.textMain, fontSize: 14, fontWeight: FontWeight.bold)),
              const Spacer(),
              Text('${cache['total_mb'] ?? 0} MB cached', style: const TextStyle(fontSize: 11, color: IdeTheme.accentEmerald, fontWeight: FontWeight.bold)),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Mount: ${status?.cacheMount ?? "/var/cas_cache (ro)"} · Deduplicates Python & Node.js packages across projects.',
            style: const TextStyle(fontSize: 11, color: IdeTheme.textMuted),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Container(
                height: 32,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(color: IdeTheme.bgCard, borderRadius: BorderRadius.circular(6), border: Border.all(color: IdeTheme.borderDark)),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: _pkgRuntime,
                    dropdownColor: IdeTheme.bgCard,
                    style: const TextStyle(fontSize: 12, color: IdeTheme.textMain),
                    items: const [
                      DropdownMenuItem(value: 'python', child: Text('Python (pip)')),
                      DropdownMenuItem(value: 'javascript', child: Text('Node.js (npm)')),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _pkgRuntime = v);
                    },
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SizedBox(
                  height: 32,
                  child: TextField(
                    controller: _pkgController,
                    style: const TextStyle(fontSize: 12, color: IdeTheme.textMain),
                    decoration: InputDecoration(
                      hintText: 'Package name (e.g. six, colorama, lodash)...',
                      hintStyle: const TextStyle(fontSize: 11, color: IdeTheme.textMuted),
                      filled: true,
                      fillColor: IdeTheme.bgCard,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: IdeTheme.borderDark)),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                onPressed: () {
                  final pkg = _pkgController.text.trim();
                  if (pkg.isNotEmpty) {
                    provider.installSandboxPackage(pkg, language: _pkgRuntime);
                    _pkgController.clear();
                  }
                },
                style: ElevatedButton.styleFrom(backgroundColor: IdeTheme.accentBlue, foregroundColor: Colors.white, minimumSize: const Size(90, 32)),
                child: const Text('Install to Cache', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: Row(
              children: [
                Expanded(child: _pkgListCard('Python Packages', pyPkgs, IdeTheme.accentBlue)),
                const SizedBox(width: 12),
                Expanded(child: _pkgListCard('Node.js Packages', nodePkgs, IdeTheme.accentEmerald)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _pkgListCard(String title, List<String> items, Color color) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: IdeTheme.bgCard, borderRadius: BorderRadius.circular(8), border: Border.all(color: IdeTheme.borderDark)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$title (${items.length})', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: color)),
          const SizedBox(height: 8),
          Expanded(
            child: items.isEmpty
                ? const Text('No packages cached yet.', style: TextStyle(fontSize: 11, color: IdeTheme.textMuted))
                : ListView.builder(
                    itemCount: items.length,
                    itemBuilder: (ctx, i) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Text('• ${items[i]}', style: IdeTheme.monoStyle.copyWith(fontSize: 11, color: IdeTheme.textMain)),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildBenchmarksTab(BuildContext context, IdeProvider provider) {
    final sec = provider.lastSecuritySuite;
    final lat = provider.lastLatencyBenchmark;
    final stor = provider.lastStorageBenchmark;

    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ElevatedButton.icon(
                onPressed: provider.isBenchmarkRunning ? null : () => provider.runSecurityTests(),
                icon: const Icon(Icons.security, size: 14),
                label: const Text('Run Security Tests (7)', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(backgroundColor: IdeTheme.accentEmerald, foregroundColor: Colors.black),
              ),
              ElevatedButton.icon(
                onPressed: provider.isBenchmarkRunning ? null : () => provider.runLatencyBenchmark(runs: 50, language: 'python'),
                icon: const Icon(Icons.speed, size: 14),
                label: const Text('Run 50x Latency Test', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(backgroundColor: IdeTheme.accentBlue, foregroundColor: Colors.white),
              ),
              ElevatedButton.icon(
                onPressed: provider.isBenchmarkRunning ? null : () => provider.runStorageBenchmark(projectCount: 6),
                icon: const Icon(Icons.storage, size: 14),
                label: const Text('Run Storage Test', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(backgroundColor: IdeTheme.accentGold, foregroundColor: Colors.black),
              ),
              if (provider.isBenchmarkRunning)
                const Padding(
                  padding: EdgeInsets.only(left: 8, top: 6),
                  child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: IdeTheme.accentEmerald)),
                ),
            ],
          ),
          const SizedBox(height: 12),
          // Summary metric cards
          Row(
            children: [
              Expanded(
                child: _summaryCard(
                  'Security (NFR3)',
                  sec != null ? '${sec['passed']}/${sec['total']} Passed' : 'Not run yet',
                  sec?['all_passed'] == true ? IdeTheme.accentEmerald : IdeTheme.textMuted,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _summaryCard(
                  'Latency (< 1000ms)',
                  lat != null ? 'Mean ${lat['total_ms']?['mean']}ms (${lat['runs']} runs)' : 'Not run yet',
                  lat?['target_met'] == true ? IdeTheme.accentEmerald : IdeTheme.textMuted,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _summaryCard(
                  'Storage (>= 80%)',
                  stor != null ? '${stor['reduction_percent']}% saved' : 'Not run yet',
                  stor?['target_met'] == true ? IdeTheme.accentEmerald : IdeTheme.textMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Text('Recorded Test Results & Telemetry (FR10)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: IdeTheme.textMain)),
          const SizedBox(height: 6),
          Expanded(
            child: provider.testResults.isEmpty
                ? const Center(child: Text('Run any benchmark or security test above to record results.', style: TextStyle(fontSize: 11, color: IdeTheme.textMuted)))
                : ListView.builder(
                    itemCount: provider.testResults.length,
                    itemBuilder: (ctx, i) {
                      final TestResultRecord t = provider.testResults[i];
                      return Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                        decoration: BoxDecoration(
                          color: IdeTheme.bgCard,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: t.passed ? IdeTheme.accentEmerald.withValues(alpha: 0.3) : IdeTheme.accentCrimson.withValues(alpha: 0.4)),
                        ),
                        child: Row(
                          children: [
                            Icon(t.passed ? Icons.check_circle : Icons.cancel, size: 14, color: t.passed ? IdeTheme.accentEmerald : IdeTheme.accentCrimson),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(t.testName, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: IdeTheme.textMain)),
                                  Text(t.actual, style: const TextStyle(fontSize: 10, color: IdeTheme.textMuted), maxLines: 2, overflow: TextOverflow.ellipsis),
                                ],
                              ),
                            ),
                            if (t.metricValue != null)
                              Text(t.metricValue!, style: IdeTheme.monoStyle.copyWith(fontSize: 10, color: IdeTheme.accentBlue)),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _summaryCard(String title, String value, Color accent) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: IdeTheme.bgCard, borderRadius: BorderRadius.circular(8), border: Border.all(color: IdeTheme.borderDark)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 10, color: IdeTheme.textMuted)),
          const SizedBox(height: 4),
          Text(value, style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: accent)),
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

class _SandboxRunnerView extends StatelessWidget {
  final IdeProvider provider;
  final void Function(String url) openUrl;
  const _SandboxRunnerView({required this.provider, required this.openUrl});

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
      decoration: const BoxDecoration(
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
      {'id': 'shell', 'label': 'Shell (POSIX)'},
      {'id': 'html', 'label': 'HTML Web'},
    ];
    final validValue = languages.any((l) => l['id'] == provider.sandboxLanguage) ? provider.sandboxLanguage : 'python';
    return Container(
      height: 28,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(color: IdeTheme.bgCard, borderRadius: BorderRadius.circular(6), border: Border.all(color: IdeTheme.borderDark)),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: validValue,
          isDense: true,
          dropdownColor: IdeTheme.bgCard,
          icon: const Icon(Icons.arrow_drop_down, size: 16, color: IdeTheme.textMuted),
          style: const TextStyle(fontSize: 12, color: IdeTheme.textMain),
          onChanged: (val) {
            if (val != null) provider.setSandboxLanguage(val);
          },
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
      return const Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(width: 36, height: 36, child: CircularProgressIndicator(strokeWidth: 2.5, color: IdeTheme.accentEmerald)),
          SizedBox(height: 16),
          Text('Executing inside temporary isolated sandbox…', style: TextStyle(fontSize: 13, color: IdeTheme.textMuted)),
        ]),
      );
    }
    final res = provider.lastSandboxResult;
    if (res == null) return _buildEmptyState(context);
    return _buildResultView(context, res);
  }

  Widget _buildEmptyState(BuildContext context) {
    final status = provider.sandboxStatus;
    final profile = status?.securityProfile ?? {};
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.shield_outlined, size: 20, color: IdeTheme.accentEmerald),
          const SizedBox(width: 10),
          const Text('Sandboxed DevEx Runtime Engine', style: TextStyle(color: IdeTheme.textMain, fontSize: 15, fontWeight: FontWeight.bold)),
          const Spacer(),
          if (status != null) Text('${status.sizeKb} KB · ${status.filesCount} files', style: const TextStyle(fontSize: 11, color: IdeTheme.textMuted)),
        ]),
        const SizedBox(height: 10),
        Text(
          'Every command & script runs inside an ephemeral isolated container (${status?.isolationBackend ?? "sandbox"}) and is removed automatically on exit.',
          style: const TextStyle(color: IdeTheme.textMuted, fontSize: 12, height: 1.5),
        ),
        const SizedBox(height: 14),
        Wrap(spacing: 8, runSpacing: 6, children: [
          _runtimeTag('Network: ${profile['networkMode'] ?? 'none'}', true),
          _runtimeTag('RootFS: Read-Only', true),
          _runtimeTag('Seccomp + NoNewPrivs', true),
          _runtimeTag('CPU ${profile['cpuLimit'] ?? 1.0} · RAM ${profile['memoryLimit'] ?? '256m'}', true),
          _runtimeTag('PIDs <= ${profile['pidsLimit'] ?? 64}', true),
          _runtimeTag('CAS Cache: Read-Only', true),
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

  Widget _buildResultView(BuildContext context, SandboxResult res) {
    return ListView(padding: const EdgeInsets.all(16), children: [
      if (res.blockedActions.isNotEmpty) ...[
        Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: IdeTheme.accentCrimson.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: IdeTheme.accentCrimson.withValues(alpha: 0.45)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.gpp_maybe_outlined, size: 16, color: IdeTheme.accentCrimson),
                  SizedBox(width: 6),
                  Text('Blocked-Action Alerts (UC5)', style: TextStyle(color: IdeTheme.accentCrimson, fontSize: 12, fontWeight: FontWeight.bold)),
                ],
              ),
              const SizedBox(height: 6),
              ...res.blockedActions.map((a) => Text('• $a', style: const TextStyle(color: IdeTheme.textMain, fontSize: 11))),
            ],
          ),
        ),
      ],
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
