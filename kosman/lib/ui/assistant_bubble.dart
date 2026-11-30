import 'package:flutter/material.dart';

import 'assistant.dart';
import 'session.dart';

/// Uses Scaffold's positioning to keep the bubble above navigation and footers.
class AssistantScaffold extends StatelessWidget {
  const AssistantScaffold({
    super.key,
    required this.body,
    this.appBar,
    this.bottomNavigationBar,
    this.assistantEnabled = true,
  });

  final Widget body;
  final PreferredSizeWidget? appBar;
  final Widget? bottomNavigationBar;
  final bool assistantEnabled;

  @override
  Widget build(BuildContext context) => AssistantArea(
    enabled: assistantEnabled,
    builder: (context, showBubble) => Scaffold(
      appBar: appBar,
      body: AssistantClearance(enabled: showBubble, child: body),
      bottomNavigationBar: bottomNavigationBar,
      floatingActionButton: showBubble ? const AssistantBubble() : null,
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
    ),
  );
}

class AssistantBubble extends StatelessWidget {
  const AssistantBubble({super.key});

  static const label = 'Buka Asisten Kosman';

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final colors = Theme.of(context).colorScheme;
    return FloatingActionButton(
      heroTag: null,
      tooltip: label,
      backgroundColor: colors.primary,
      foregroundColor: colors.onPrimary,
      shape: const CircleBorder(),
      onPressed: () =>
          session.openAssistant(() => go(context, const AssistantPage())),
      child: const Icon(Icons.chat_bubble_outline_rounded),
    );
  }
}

/// Leave room after the last row so it can scroll above the bubble.
class AssistantClearance extends InheritedWidget {
  const AssistantClearance({
    super.key,
    required super.child,
    required this.enabled,
  });

  final bool enabled;

  static double bottomPaddingOf(BuildContext context) {
    final clearance = context
        .dependOnInheritedWidgetOfExactType<AssistantClearance>();
    return clearance?.enabled == true ? 86 : 28;
  }

  @override
  bool updateShouldNotify(AssistantClearance oldWidget) =>
      enabled != oldWidget.enabled;
}

/// Reads the device insets before Scaffold consumes them for its body.
class AssistantArea extends StatelessWidget {
  const AssistantArea({
    super.key,
    required this.enabled,
    required this.builder,
  });

  final bool enabled;
  final Widget Function(BuildContext context, bool showBubble) builder;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final keyboardClosed = MediaQuery.viewInsetsOf(context).bottom == 0;
    return ValueListenableBuilder(
      valueListenable: session.assistantOpen,
      builder: (context, open, _) => builder(
        context,
        enabled && session.unlocked && !open && keyboardClosed,
      ),
    );
  }
}
