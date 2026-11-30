import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/models.dart';
import '../services/files.dart';
import 'assistant_bubble.dart';

const forest = Color(0xff244a3c);
const ivory = Color(0xfff5f5f0);
const sage = Color(0xffd8e3d9);
const charcoal = Color(0xff252a27);
const subdued = Color(0xff515c54);
const line = Color(0xffdfe4df);
const warning = Color(0xff9b4500);
const danger = Color(0xffba1a1a);

const softGreen = Color(0xffe8f1e9);
const lightWarning = Color(0xffffeee4);

ThemeData kosmanTheme() {
  const shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(12)),
  );
  const normalBorder = OutlineInputBorder(
    borderRadius: BorderRadius.all(Radius.circular(12)),
    borderSide: BorderSide(color: Color(0xffc8d0c9)),
  );
  final colors =
      ColorScheme.fromSeed(
        seedColor: forest,
        brightness: Brightness.light,
      ).copyWith(
        primary: forest,
        onPrimary: Colors.white,
        primaryContainer: sage,
        onPrimaryContainer: forest,
        secondary: forest,
        secondaryContainer: sage,
        onSecondaryContainer: forest,
        surface: Colors.white,
        onSurface: charcoal,
        onSurfaceVariant: subdued,
        outline: const Color(0xff738077),
        outlineVariant: line,
        surfaceContainer: ivory,
        surfaceContainerHigh: softGreen,
        error: danger,
        onError: Colors.white,
        errorContainer: const Color(0xffffeaea),
        onErrorContainer: danger,
        inverseSurface: forest,
        onInverseSurface: Colors.white,
      );
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    colorScheme: colors,
    fontFamily: 'Inter',
  );
  final text = base.textTheme.apply(
    bodyColor: charcoal,
    displayColor: charcoal,
  );
  return base.copyWith(
    scaffoldBackgroundColor: ivory,
    canvasColor: Colors.white,
    iconTheme: const IconThemeData(color: forest),
    dividerTheme: const DividerThemeData(color: line, thickness: 1),
    textTheme: text.copyWith(
      headlineLarge: text.headlineLarge!.copyWith(
        fontFamily: 'Plus Jakarta Sans',
        fontWeight: FontWeight.w700,
        fontSize: 28,
        letterSpacing: -.7,
        color: charcoal,
      ),
      headlineSmall: text.headlineSmall!.copyWith(
        fontFamily: 'Plus Jakarta Sans',
        fontWeight: FontWeight.w700,
        fontSize: 24,
        letterSpacing: -.4,
        color: charcoal,
      ),
      titleLarge: text.titleLarge!.copyWith(
        fontFamily: 'Plus Jakarta Sans',
        fontWeight: FontWeight.w700,
        fontSize: 18,
        color: charcoal,
      ),
      titleMedium: text.titleMedium!.copyWith(
        fontWeight: FontWeight.w600,
        fontSize: 16,
        height: 1.3,
        color: charcoal,
      ),
      bodyLarge: text.bodyLarge!.copyWith(
        fontSize: 16,
        height: 1.5,
        color: charcoal,
      ),
      bodyMedium: text.bodyMedium!.copyWith(
        fontSize: 14,
        height: 1.45,
        color: charcoal,
      ),
      bodySmall: text.bodySmall!.copyWith(
        fontSize: 12,
        height: 1.4,
        color: subdued,
      ),
      labelLarge: text.labelLarge!.copyWith(
        fontWeight: FontWeight.w600,
        fontSize: 14,
      ),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: ivory,
      foregroundColor: charcoal,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      iconTheme: IconThemeData(color: forest),
      actionsIconTheme: IconThemeData(color: forest),
      titleTextStyle: TextStyle(
        color: charcoal,
        fontFamily: 'Plus Jakarta Sans',
        fontSize: 22,
        fontWeight: FontWeight.w700,
      ),
      systemOverlayStyle: SystemUiOverlayStyle.dark,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      indicatorColor: sage,
      elevation: 0,
      height: 70,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected) ? forest : subdued,
          size: 24,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          color: states.contains(WidgetState.selected) ? forest : subdued,
          fontFamily: 'Inter',
          fontSize: 11,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w500,
        ),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: forest,
        foregroundColor: Colors.white,
        disabledBackgroundColor: sage,
        disabledForegroundColor: subdued,
        shape: shape,
        minimumSize: const Size(48, 48),
        textStyle: const TextStyle(
          fontFamily: 'Inter',
          fontWeight: FontWeight.w600,
          fontSize: 14,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: forest,
        backgroundColor: Colors.white,
        disabledForegroundColor: subdued,
        shape: shape,
        minimumSize: const Size(48, 48),
        side: const BorderSide(color: Color(0xffbccbc0)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: forest,
        disabledForegroundColor: subdued,
        textStyle: const TextStyle(
          fontFamily: 'Inter',
          fontWeight: FontWeight.w700,
          fontSize: 13,
        ),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: Colors.white,
      selectedColor: sage,
      labelStyle: const TextStyle(
        color: forest,
        fontFamily: 'Inter',
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
      secondaryLabelStyle: const TextStyle(
        color: forest,
        fontFamily: 'Inter',
        fontSize: 12,
        fontWeight: FontWeight.w700,
      ),
      side: const BorderSide(color: line),
      shape: const StadiumBorder(),
      checkmarkColor: forest,
    ),
    inputDecorationTheme: const InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      floatingLabelBehavior: FloatingLabelBehavior.always,
      contentPadding: EdgeInsets.symmetric(horizontal: 15, vertical: 16),
      labelStyle: TextStyle(color: subdued, fontSize: 14),
      floatingLabelStyle: TextStyle(
        color: forest,
        fontWeight: FontWeight.w600,
        fontSize: 14,
      ),
      hintStyle: TextStyle(color: subdued, fontSize: 14),
      helperStyle: TextStyle(color: subdued, fontSize: 12),
      errorStyle: TextStyle(color: danger, fontSize: 12),
      prefixIconColor: forest,
      suffixIconColor: forest,
      prefixStyle: TextStyle(color: charcoal),
      border: normalBorder,
      enabledBorder: normalBorder,
      disabledBorder: normalBorder,
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(12)),
        borderSide: BorderSide(color: forest, width: 1.6),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(12)),
        borderSide: BorderSide(color: danger),
      ),
    ),
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: forest,
      selectionColor: sage,
      selectionHandleColor: forest,
    ),
    dialogTheme: const DialogThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: TextStyle(
        color: charcoal,
        fontFamily: 'Plus Jakarta Sans',
        fontSize: 20,
        fontWeight: FontWeight.w700,
      ),
      contentTextStyle: TextStyle(
        color: charcoal,
        fontFamily: 'Inter',
        fontSize: 14,
        height: 1.5,
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: ivory,
      surfaceTintColor: Colors.transparent,
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: forest,
      contentTextStyle: TextStyle(
        color: Colors.white,
        fontSize: 14,
        fontFamily: 'Inter',
      ),
      actionTextColor: Colors.white,
      behavior: SnackBarBehavior.fixed,
    ),
  );
}

class Surface extends StatelessWidget {
  const Surface({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
  });
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: line),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: DefaultTextStyle.merge(
          style: const TextStyle(color: charcoal),
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

class Tile extends StatelessWidget {
  const Tile(
    this.icon,
    this.title, {
    super.key,
    this.subtitle,
    this.trailing,
    this.onTap,
  });
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Surface(
    onTap: onTap,
    padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
    child: Row(
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: softGreen,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: forest, size: 22),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              if (subtitle != null && subtitle!.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  subtitle!,
                  style: const TextStyle(
                    color: subdued,
                    fontSize: 13,
                    height: 1.4,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 135),
            child: trailing!,
          ),
        ],
        if (trailing == null && onTap != null)
          const Icon(Icons.chevron_right_rounded, color: subdued, size: 20),
      ],
    ),
  );
}

class Status extends StatelessWidget {
  const Status(this.label, {super.key, this.color = forest});
  final String label;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .10),
      borderRadius: BorderRadius.circular(30),
    ),
    child: Text(
      label,
      style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.w600),
    ),
  );
}

class Money extends StatelessWidget {
  const Money(this.amount, {super.key, this.size = 18, this.color = charcoal});
  final int amount;
  final double size;
  final Color color;
  @override
  Widget build(BuildContext context) => Text(
    rupiah(amount),
    style: TextStyle(
      color: color,
      fontSize: size,
      fontWeight: FontWeight.w700,
      letterSpacing: -.45,
      fontFeatures: const [FontFeature.tabularFigures()],
    ),
  );
}

class Empty extends StatelessWidget {
  const Empty(
    this.icon,
    this.title,
    this.body, {
    super.key,
    this.action,
    this.onAction,
  });
  final IconData icon;
  final String title;
  final String body;
  final String? action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => Surface(
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Column(
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: const BoxDecoration(
              color: softGreen,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: forest, size: 29),
          ),
          const SizedBox(height: 10),
          Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 5),
          Text(
            body,
            textAlign: TextAlign.center,
            style: const TextStyle(color: subdued, fontSize: 13),
          ),
          if (action != null) ...[
            const SizedBox(height: 12),
            FilledButton(onPressed: onAction, child: Text(action!)),
          ],
        ],
      ),
    ),
  );
}

class Section extends StatelessWidget {
  const Section(this.title, {super.key, this.action, this.onAction});
  final String title;
  final String? action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(title, style: Theme.of(context).textTheme.titleLarge),
      ),
      if (action != null) TextButton(onPressed: onAction, child: Text(action!)),
    ],
  );
}

class PageList extends StatelessWidget {
  const PageList(this.children, {super.key});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 620),
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          12,
          16,
          AssistantClearance.bottomPaddingOf(context),
        ),
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) SizedBox(height: children[i] is Section ? 12 : 10),
            children[i],
          ],
        ],
      ),
    ),
  );
}

class AsyncView<T> extends StatelessWidget {
  const AsyncView({
    super.key,
    required this.future,
    required this.builder,
    this.retry,
  });
  final Future<T> future;
  final Widget Function(T) builder;
  final VoidCallback? retry;
  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
    future: future,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snapshot.hasError) {
        return PageList([
          Empty(
            Icons.error_outline,
            'Data gagal dibuka',
            describeError(snapshot.error!),
            action: retry == null ? null : 'Coba lagi',
            onAction: retry,
          ),
        ]);
      }
      return builder(snapshot.data as T);
    },
  );
}

String describeError(Object error) =>
    error is KosmanError ? error.message : 'Periksa penyimpanan dan coba lagi.';

void toast(BuildContext context, String message) => ScaffoldMessenger.of(
  context,
).showSnackBar(SnackBar(content: Text(message)));

Future<bool> confirm(
  BuildContext context,
  String title,
  String body,
  String action,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

enum FieldKind {
  text,
  money,
  date,
  month,
  choice,
  quickChoice,
  integer,
  file,
  secret,
}

class Field {
  const Field(
    this.key,
    this.label, {
    this.kind = FieldKind.text,
    this.initial = '',
    this.required = true,
    this.options = const {},
    this.multiline = false,
    this.phone = false,
    this.help,
    this.visible,
  });
  final String key;
  final String label;
  final FieldKind kind;
  final String initial;
  final bool required;
  final Map<String, String> options;
  final bool multiline;
  final bool phone;
  final String? help;
  final bool Function(Map<String, String>)? visible;
}

class Values {
  const Values(this.values, this.file);
  final Map<String, String> values;
  final AttachmentInput? file;
  String operator [](String key) => values[key] ?? '';
  int amount(String key) => int.tryParse(this[key].replaceAll('.', '')) ?? 0;
}

typedef FieldUpdate =
    void Function(String key, Map<String, TextEditingController> controls);

String nominalText(int value) => rupiah(value).replaceFirst('Rp ', '');

class RupiahInput extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return const TextEditingValue();
    if (digits.length > 12) return oldValue;
    final value = nominalText(int.parse(digits));
    final offset = newValue.selection.end.clamp(0, newValue.text.length);
    final right = newValue.text
        .substring(offset)
        .replaceAll(RegExp(r'[^0-9]'), '')
        .length;
    var position = value.length;
    var remaining = right;
    while (position > 0 && remaining > 0) {
      position--;
      if (value[position] != '.') remaining--;
    }
    return TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: position),
    );
  }
}

Future<bool> openForm(
  BuildContext context,
  String title,
  List<Field> fields,
  Future<void> Function(Values) save, {
  String button = 'Simpan',
  FieldUpdate? onFieldChanged,
  bool repeat = false,
  VoidCallback? onSaved,
}) async {
  ScaffoldMessenger.maybeOf(context)?.removeCurrentSnackBar();
  return await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => Editor(
            title: title,
            fields: fields,
            save: save,
            button: button,
            onFieldChanged: onFieldChanged,
            repeat: repeat,
            onSaved: onSaved,
          ),
        ),
      ) ??
      false;
}

class Editor extends StatefulWidget {
  const Editor({
    super.key,
    required this.title,
    required this.fields,
    required this.save,
    required this.button,
    this.onFieldChanged,
    this.repeat = false,
    this.onSaved,
  });
  final String title;
  final List<Field> fields;
  final Future<void> Function(Values) save;
  final String button;
  final FieldUpdate? onFieldChanged;
  final bool repeat;
  final VoidCallback? onSaved;
  @override
  State<Editor> createState() => _EditorState();
}

class _EditorState extends State<Editor> {
  final form = GlobalKey<FormState>();
  late final controllers = {
    for (final field in widget.fields)
      field.key: TextEditingController(
        text: field.kind == FieldKind.money && field.initial.isNotEmpty
            ? nominalText(int.tryParse(field.initial.replaceAll('.', '')) ?? 0)
            : field.initial,
      ),
  };
  AttachmentInput? file;
  bool busy = false;
  String? error;
  String? success;

  @override
  void dispose() {
    for (final controller in controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> submit({bool again = false}) async {
    if (busy || !form.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = null;
      success = null;
    });
    try {
      await widget.save(
        Values(
          controllers.map((key, value) => MapEntry(key, value.text.trim())),
          file,
        ),
      );
      if (mounted) {
        widget.onSaved?.call();
        if (again) {
          setState(() {
            controllers['name']?.clear();
            controllers['phone']?.clear();
            controllers['identity']?.clear();
            if (controllers.containsKey('phone')) {
              controllers['emergency']?.clear();
              controllers['notes']?.clear();
            }
            file = null;
            success = 'Data disimpan. Tambahkan data berikutnya.';
          });
        } else {
          Navigator.pop(context, true);
        }
      }
    } catch (exception) {
      if (mounted) setState(() => error = describeError(exception));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> attach({bool camera = false}) async {
    try {
      final chosen = camera ? await takePhoto() : await pickAttachment();
      if (mounted && chosen != null) setState(() => file = chosen);
    } catch (exception) {
      if (mounted) setState(() => error = describeError(exception));
    }
  }

  Future<void> selectDate(Field field) async {
    final controller = controllers[field.key]!;
    final initial = DateTime.tryParse(
      field.kind == FieldKind.month ? '${controller.text}-01' : controller.text,
    );
    final first = DateTime(1900);
    final last = DateTime(2199, 12, 31);
    final proposed = initial ?? DateTime.now();
    final chosen = await showDatePicker(
      context: context,
      initialDate: proposed.isBefore(first)
          ? first
          : proposed.isAfter(last)
          ? last
          : proposed,
      firstDate: first,
      lastDate: last,
      helpText: field.kind == FieldKind.month
          ? 'Pilih tanggal dalam bulan tagihan'
          : field.label,
    );
    if (!mounted || chosen == null) return;
    controller.text = field.kind == FieldKind.month
        ? day(chosen).substring(0, 7)
        : day(chosen);
    changed(field.key);
  }

  Map<String, String> get currentValues =>
      controllers.map((key, value) => MapEntry(key, value.text));

  void changed(String key) {
    if (widget.onFieldChanged != null) widget.onFieldChanged!(key, controllers);
    setState(() {});
  }

  Future<String?> searchOptions(Field field) {
    var query = '';
    return showDialog<String>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (context, update) {
          final matches = field.options.entries
              .where((item) => item.value.toLowerCase().contains(query))
              .toList();
          return AlertDialog(
            title: Text(field.label),
            content: SizedBox(
              width: 420,
              height: 350,
              child: Column(
                children: [
                  TextField(
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      hintText: 'Cari pilihan',
                    ),
                    onChanged: (text) =>
                        update(() => query = text.trim().toLowerCase()),
                  ),
                  Expanded(
                    child: ListView(
                      children: [
                        for (final item in matches)
                          ListTile(
                            title: Text(item.value),
                            onTap: () => Navigator.pop(dialog, item.key),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog),
                child: const Text('Batal'),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget fieldView(Field field) {
    final controller = controllers[field.key]!;
    final decoration = InputDecoration(
      labelText: field.label,
      helperText: field.help,
      helperMaxLines: 3,
    );
    String? requiredValue(String? value) =>
        field.required && (value == null || value.trim().isEmpty)
        ? '${field.label} wajib diisi.'
        : null;
    switch (field.kind) {
      case FieldKind.file:
        return Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: busy ? null : attach,
                icon: const Icon(Icons.attach_file),
                label: Text(file?.name ?? field.label),
              ),
            ),
            IconButton(
              tooltip: 'Ambil foto',
              onPressed: busy ? null : () => attach(camera: true),
              icon: const Icon(Icons.photo_camera_outlined),
            ),
            if (file != null)
              IconButton(
                tooltip: 'Lepas lampiran',
                onPressed: busy ? null : () => setState(() => file = null),
                icon: const Icon(Icons.close),
              ),
          ],
        );
      case FieldKind.quickChoice:
        return FormField<String>(
          initialValue: controller.text,
          validator: requiredValue,
          builder: (state) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                field.label,
                style: const TextStyle(
                  color: subdued,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Wrap(
                spacing: 7,
                runSpacing: 5,
                children: [
                  for (final item in field.options.entries)
                    ChoiceChip(
                      label: Text(item.value),
                      selected: controller.text == item.key,
                      showCheckmark: false,
                      onSelected: busy
                          ? null
                          : (_) {
                              controller.text = item.key;
                              state.didChange(item.key);
                              changed(field.key);
                            },
                    ),
                ],
              ),
              if (state.hasError)
                Text(
                  state.errorText!,
                  style: const TextStyle(color: danger, fontSize: 12),
                ),
              if (field.help != null)
                Text(
                  field.help!,
                  style: const TextStyle(color: subdued, fontSize: 12),
                ),
            ],
          ),
        );
      case FieldKind.choice:
        if (field.options.length > 10) {
          return FormField<String>(
            initialValue: controller.text,
            validator: requiredValue,
            builder: (state) => InkWell(
              onTap: busy
                  ? null
                  : () async {
                      final choice = await searchOptions(field);
                      if (!mounted || choice == null) return;
                      controller.text = choice;
                      state.didChange(choice);
                      changed(field.key);
                    },
              child: InputDecorator(
                decoration: decoration.copyWith(
                  errorText: state.errorText,
                  suffixIcon: const Icon(Icons.search),
                ),
                child: Text(
                  field.options[controller.text] ??
                      'Pilih ${field.label.toLowerCase()}',
                  style: const TextStyle(color: charcoal),
                ),
              ),
            ),
          );
        }
        return DropdownButtonFormField<String>(
          dropdownColor: Colors.white,
          style: const TextStyle(
            color: charcoal,
            fontFamily: 'Inter',
            fontSize: 15,
          ),
          value: controller.text.isEmpty ? null : controller.text,
          isExpanded: true,
          decoration: decoration,
          validator: requiredValue,
          items: field.options.entries
              .map(
                (entry) => DropdownMenuItem(
                  value: entry.key,
                  child: Text(entry.value, overflow: TextOverflow.ellipsis),
                ),
              )
              .toList(),
          onChanged: busy
              ? null
              : (value) {
                  controller.text = value ?? '';
                  changed(field.key);
                },
        );
      case FieldKind.date:
      case FieldKind.month:
        return TextFormField(
          style: const TextStyle(
            color: charcoal,
            fontFamily: 'Inter',
            fontSize: 15,
          ),
          controller: controller,
          readOnly: true,
          onTap: busy ? null : () => selectDate(field),
          decoration: decoration.copyWith(
            suffixIcon: field.kind == FieldKind.month
                ? const Icon(Icons.calendar_today_outlined)
                : PopupMenuButton<String>(
                    tooltip: 'Pilihan tanggal',
                    enabled: !busy,
                    icon: const Icon(Icons.calendar_today_outlined),
                    onSelected: (value) {
                      if (value == 'clear') {
                        controller.clear();
                        changed(field.key);
                        return;
                      }
                      if (value == 'calendar') {
                        selectDate(field);
                        return;
                      }
                      controller.text = value == 'today'
                          ? today()
                          : nextDay(today());
                      changed(field.key);
                    },
                    itemBuilder: (_) => [
                      if (!field.required)
                        const PopupMenuItem(
                          value: 'clear',
                          child: Text('Kosongkan'),
                        ),
                      const PopupMenuItem(
                        value: 'today',
                        child: Text('Hari ini'),
                      ),
                      const PopupMenuItem(
                        value: 'tomorrow',
                        child: Text('Besok'),
                      ),
                      const PopupMenuItem(
                        value: 'calendar',
                        child: Text('Pilih tanggal'),
                      ),
                    ],
                  ),
          ),
          validator: requiredValue,
        );
      case FieldKind.text:
      case FieldKind.integer:
      case FieldKind.money:
      case FieldKind.secret:
        final money = field.kind == FieldKind.money;
        return TextFormField(
          style: const TextStyle(
            color: charcoal,
            fontFamily: 'Inter',
            fontSize: 15,
          ),
          controller: controller,
          enabled: !busy,
          obscureText: field.kind == FieldKind.secret,
          autocorrect: field.kind != FieldKind.secret,
          minLines: field.multiline ? 3 : 1,
          maxLines: field.multiline ? 4 : 1,
          keyboardType: money || field.kind == FieldKind.integer
              ? TextInputType.number
              : field.phone
              ? TextInputType.phone
              : TextInputType.text,
          inputFormatters: money
              ? [RupiahInput()]
              : field.kind == FieldKind.integer
              ? [FilteringTextInputFormatter.digitsOnly]
              : null,
          onChanged: widget.onFieldChanged == null
              ? null
              : (_) => changed(field.key),
          decoration: decoration.copyWith(prefixText: money ? 'Rp  ' : null),
          validator: requiredValue,
        );
    }
  }

  @override
  Widget build(BuildContext context) => AssistantArea(
    enabled: !busy,
    builder: (context, showBubble) => PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: AppBar(title: Text(widget.title)),
        body: SafeArea(
          top: false,
          child: Form(
            key: form,
            child: Column(
              children: [
                Expanded(
                  child: AssistantClearance(
                    enabled: showBubble,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        PageList([
                          if (success != null)
                            Surface(
                              child: Text(
                                success!,
                                style: const TextStyle(color: forest),
                              ),
                            ),
                          ...widget.fields
                              .where(
                                (field) =>
                                    field.visible?.call(currentValues) ?? true,
                              )
                              .map(fieldView),
                        ]),
                        if (showBubble)
                          const PositionedDirectional(
                            end: 16,
                            bottom: 16,
                            child: AssistantBubble(),
                          ),
                      ],
                    ),
                  ),
                ),
                Container(
                  width: double.infinity,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    border: Border(top: BorderSide(color: line)),
                  ),
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 588),
                      child: SizedBox(
                        width: double.infinity,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (error != null)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Text(
                                  error!,
                                  style: const TextStyle(
                                    color: danger,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            if (widget.repeat)
                              OutlinedButton(
                                onPressed: busy
                                    ? null
                                    : () => submit(again: true),
                                child: const Text('Simpan & tambah lagi'),
                              ),
                            FilledButton(
                              onPressed: busy ? null : () => submit(),
                              child: Text(busy ? 'Memproses…' : widget.button),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class FeatureButton extends StatelessWidget {
  const FeatureButton(this.icon, this.label, {super.key, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    child: InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 3),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: softGreen,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: forest, size: 24),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: charcoal,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                height: 1.3,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class OccupancyCard extends StatelessWidget {
  const OccupancyCard({
    super.key,
    required this.total,
    required this.occupied,
    this.title = 'Kondisi kamar',
    this.reserved = 0,
    this.onTap,
  });
  final int total;
  final int occupied;
  final int reserved;
  final String title;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final fraction = total == 0 ? 0.0 : (occupied / total).clamp(0.0, 1.0);
    return Surface(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              Status('${(fraction * 100).round()}% terisi'),
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              minHeight: 8,
              value: fraction,
              color: forest,
              backgroundColor: sage,
            ),
          ),
          const SizedBox(height: 15),
          RoomCounts(total: total, occupied: occupied, reserved: reserved),
          if (reserved > 0)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                '$reserved kamar terjadwal',
                style: const TextStyle(color: subdued, fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }
}

class RoomCounts extends StatelessWidget {
  const RoomCounts({
    super.key,
    required this.total,
    required this.occupied,
    this.reserved = 0,
  });
  final int total;
  final int occupied;
  final int reserved;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      _count('Total kamar', total, charcoal, false),
      _count('Terisi', occupied, forest, true),
      _count('Tersedia', total - occupied - reserved, warning, true),
    ],
  );
  Widget _count(String label, int count, Color color, bool separated) =>
      Expanded(
        child: Container(
          padding: EdgeInsets.only(left: separated ? 12 : 0),
          decoration: separated
              ? const BoxDecoration(
                  border: Border(left: BorderSide(color: line)),
                )
              : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$count',
                style: TextStyle(
                  color: color,
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -.5,
                ),
              ),
              const SizedBox(height: 3),
              Text(label, style: const TextStyle(color: subdued, fontSize: 12)),
            ],
          ),
        ),
      );
}

class BalanceCard extends StatelessWidget {
  const BalanceCard({
    super.key,
    required this.label,
    required this.amount,
    this.caption,
  });
  final String label;
  final int amount;
  final String? caption;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: forest,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Stack(
      children: [
        const Positioned(
          right: -5,
          bottom: -10,
          child: Icon(
            Icons.account_balance_wallet_outlined,
            color: Color(0xff3d6555),
            size: 118,
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(19),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  color: Color(0xffe5f2e9),
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 9),
              Money(amount, size: 29, color: Colors.white),
              if (caption != null) ...[
                const SizedBox(height: 9),
                Text(
                  caption!,
                  style: const TextStyle(
                    color: Color(0xffe5f2e9),
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    ),
  );
}
