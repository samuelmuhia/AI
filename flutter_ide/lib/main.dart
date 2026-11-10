import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'providers/ide_provider.dart';
import 'theme/ide_theme.dart';
import 'widgets/top_bar.dart';
import 'widgets/file_explorer.dart';
import 'widgets/code_editor.dart';
import 'widgets/ai_copilot_panel.dart';
import 'widgets/terminal_panel.dart';
import 'widgets/sandbox_window.dart';

void main() {
  runApp(
    ChangeNotifierProvider(
      create: (_) => IdeProvider(),
      child: const AuraApp(),
    ),
  );
}

class AuraApp extends StatelessWidget {
  const AuraApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Aura AI IDE',
      debugShowCheckedModeBanner: false,
      theme: IdeTheme.darkTheme,
      home: const AuraMainScreen(),
    );
  }
}

class AuraMainScreen extends StatelessWidget {
  const AuraMainScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<IdeProvider>();

    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            // ── Base IDE layout ──────────────────────────────────────
            Column(
              children: [
                // Top App Bar & Menu Controls
                const TopBar(),

                // Main IDE Workspace
                Expanded(
                  child: Row(
                    children: [
                      // Left Sidebar
                      const FileExplorer(),

                      // Center Code Editor & Terminal
                      Expanded(
                        child: Column(
                          children: [
                            const Expanded(child: CodeEditor()),
                            if (provider.isTerminalVisible) const TerminalPanel(),
                          ],
                        ),
                      ),

                      // Right AI Copilot Panel
                      if (provider.isCopilotVisible) const AICopilotPanel(),
                    ],
                  ),
                ),
              ],
            ),

            // ── Floating Sandbox Window overlay ──────────────────────
            if (provider.isSandboxWindowOpen) const SandboxWindow(),
          ],
        ),
      ),
    );
  }
}

