import 'package:flutter/material.dart';

import '../data/store.dart';
import '../services/reminders.dart';
import '../services/security.dart';
import 'assistant_bubble.dart';
import 'components.dart';

class Session extends ChangeNotifier {
  Session(this.store, this.pin, this.device);
  final Store store;
  final PinService pin;
  final DeviceReminders device;
  bool unlocked = false;
  bool configured = false;
  final assistantOpen = ValueNotifier(false);
  bool _disposed = false;

  Future<void> openAssistant(Future<void> Function() show) async {
    if (!unlocked || assistantOpen.value || _disposed) return;
    assistantOpen.value = true;
    try {
      await show();
    } finally {
      if (!_disposed) assistantOpen.value = false;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    assistantOpen.dispose();
    super.dispose();
  }

  bool _refreshing = false;
  bool _refreshRequested = false;
  String? property;
  String? reminderError;

  Future<void> open(String code, {bool create = false}) async {
    if (create) {
      await pin.create(code);
    } else {
      await pin.unlock(code);
    }
    configured = true;
    unlocked = true;
    changed();
  }

  void lock() {
    unlocked = false;
    notifyListeners();
  }

  void selectProperty(String? id) {
    property = id;
    changed();
  }

  void changed() {
    notifyListeners();
    _refreshRequested = true;
    if (!_refreshing) refreshReminders();
  }

  Future<void> refreshReminders() async {
    _refreshing = true;
    try {
      while (_refreshRequested) {
        _refreshRequested = false;
        try {
          await device.refresh(store);
          reminderError = null;
        } catch (_) {
          reminderError = 'Pengingat Android gagal diperbarui.';
        }
      }
    } finally {
      _refreshing = false;
    }
  }
}

class SessionScope extends InheritedWidget {
  const SessionScope({super.key, required this.session, required super.child});
  final Session session;
  static Session of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SessionScope>()!.session;
  @override
  bool updateShouldNotify(SessionScope oldWidget) =>
      session != oldWidget.session;
}

class DataScreen<T> extends StatelessWidget {
  const DataScreen({
    super.key,
    this.title,
    required this.read,
    required this.render,
    this.actions,
  });
  final String? title;
  final Future<T> Function(Session) read;
  final Widget Function(BuildContext, Session, T) render;
  final List<Widget>? actions;
  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final body = AnimatedBuilder(
      animation: session,
      builder: (context, _) => AsyncView(
        future: read(session),
        retry: session.changed,
        builder: (state) => render(context, session, state),
      ),
    );
    return title == null
        ? body
        : AssistantScaffold(
            appBar: AppBar(title: Text(title!), actions: actions),
            body: body,
          );
  }
}

Future<void> go(BuildContext context, Widget page) async {
  ScaffoldMessenger.maybeOf(context)?.removeCurrentSnackBar();
  await Navigator.of(
    context,
  ).push<void>(MaterialPageRoute(builder: (_) => page));
}

Future<void> edit(
  BuildContext context,
  Session session,
  String title,
  List<Field> fields,
  Future<void> Function(Values) save, {
  String button = 'Simpan',
  FieldUpdate? onFieldChanged,
  bool repeat = false,
}) async {
  if (await openForm(
    context,
    title,
    fields,
    save,
    button: button,
    onFieldChanged: onFieldChanged,
    repeat: repeat,
    onSaved: repeat ? session.changed : null,
  )) {
    session.changed();
    if (context.mounted) toast(context, 'Perubahan disimpan.');
  }
}

Future<void> perform(
  BuildContext context,
  Session session,
  Future<void> Function() action,
  String message,
) async {
  try {
    await action();
    session.changed();
    if (context.mounted) toast(context, message);
  } catch (error) {
    if (context.mounted) toast(context, describeError(error));
  }
}
