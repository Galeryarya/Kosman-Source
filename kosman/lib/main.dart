import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'data/store.dart';
import 'services/reminders.dart';
import 'services/security.dart';
import 'ui/components.dart';
import 'ui/dashboard.dart';
import 'ui/profile.dart';
import 'ui/session.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const KosmanApp());
}

class KosmanApp extends StatefulWidget {
  const KosmanApp({super.key});
  @override
  State<KosmanApp> createState() => _KosmanAppState();
}

class _KosmanAppState extends State<KosmanApp> {
  late var initialization = start();

  Future<Session> start() async {
    final database = await KosmanDatabase.open();
    try {
      final session = Session(Store(database), PinService(), DeviceReminders());
      session.configured = await session.pin.hasPin();
      try {
        await session.device.initialize();
      } catch (_) {
        session.reminderError = 'Pengingat Android gagal diinisialisasi.';
      }
      return session;
    } catch (_) {
      await database.close();
      rethrow;
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: initialization,
    builder: (context, snapshot) {
      final session = snapshot.data;
      final app = MaterialApp(
        title: 'Kosman',
        debugShowCheckedModeBanner: false,
        theme: kosmanTheme(),
        themeMode: ThemeMode.light,
        locale: const Locale('id', 'ID'),
        supportedLocales: const [Locale('id', 'ID')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: session != null
            ? Gate(session)
            : Scaffold(
                body: Center(
                  child: snapshot.hasError
                      ? Padding(
                          padding: const EdgeInsets.all(24),
                          child: Empty(
                            Icons.lock_outline,
                            'Kosman gagal dibuka',
                            'Periksa penyimpanan perangkat dan coba lagi.',
                            action: 'Coba lagi',
                            onAction: () =>
                                setState(() => initialization = start()),
                          ),
                        )
                      : const Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            BrandMark(),
                            SizedBox(height: 18),
                            CircularProgressIndicator(),
                          ],
                        ),
                ),
              ),
      );
      return session == null ? app : SessionScope(session: session, child: app);
    },
  );
}

class Gate extends StatefulWidget {
  const Gate(this.session, {super.key});
  final Session session;
  @override
  State<Gate> createState() => _GateState();
}

class _GateState extends State<Gate> {
  final pin = TextEditingController();
  final confirmation = TextEditingController();
  final owner = TextEditingController();
  String salutation = 'name';
  bool onboarding = true;
  bool busy = false;
  String? error;

  @override
  void dispose() {
    pin.dispose();
    confirmation.dispose();
    owner.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (busy) return;
    final s = widget.session;
    final creating = !s.configured;
    if (pin.text.length != 4 || (creating && pin.text != confirmation.text)) {
      setState(
        () => error = pin.text.length != 4
            ? 'Masukkan 4 digit PIN.'
            : 'Konfirmasi PIN tidak sama.',
      );
      return;
    }
    setState(() {
      error = null;
      busy = true;
    });
    try {
      if (creating) await OwnerProfile.save(s, owner.text, salutation);
      await s.open(pin.text, create: creating);
      pin.clear();
      confirmation.clear();
    } catch (exception) {
      if (mounted) setState(() => error = describeError(exception));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget pinField(TextEditingController controller, String label) => TextField(
    controller: controller,
    style: const TextStyle(color: charcoal, fontSize: 17, letterSpacing: 2),
    enabled: !busy,
    keyboardType: TextInputType.number,
    obscureText: true,
    autocorrect: false,
    enableSuggestions: false,
    inputFormatters: [
      FilteringTextInputFormatter.digitsOnly,
      LengthLimitingTextInputFormatter(4),
    ],
    decoration: InputDecoration(
      labelText: label,
      prefixIcon: const Icon(Icons.dialpad_rounded),
    ),
  );

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.session,
    builder: (context, _) {
      final s = widget.session;
      if (s.unlocked) return const DashboardShell();
      final intro = !s.configured && onboarding;
      return Scaffold(
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 26),
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: 420,
                    minHeight: (constraints.maxHeight - 52).clamp(
                      0,
                      double.infinity,
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: intro || s.configured
                        ? MainAxisAlignment.center
                        : MainAxisAlignment.start,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const BrandMark(),
                          const SizedBox(width: 12),
                          Text(
                            'Kosman',
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                          const Spacer(),
                          if (!intro && !s.configured)
                            TextButton(
                              onPressed: busy
                                  ? null
                                  : () => setState(() => onboarding = true),
                              child: const Text('Kembali'),
                            ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      Text(
                        intro
                            ? 'Kelola kos dengan\nlebih teratur.'
                            : s.configured
                            ? 'Masuk ke Kosman'
                            : 'Buat PIN keamanan',
                        style: Theme.of(context).textTheme.headlineLarge
                            ?.copyWith(
                              color: forest,
                              fontSize: 32,
                              height: 1.18,
                            ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        intro
                            ? 'Properti, penghuni, sewa, dan keuangan dalam satu aplikasi. Data tersimpan di perangkat ini.'
                            : s.configured
                            ? 'Masukkan PIN 4 digit untuk membuka data kos.'
                            : 'Personalisasikan profil dan lindungi data Kosman dengan 4 angka PIN.',
                        style: const TextStyle(
                          color: subdued,
                          fontSize: 14,
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 24),
                      if (intro) ...[
                        const Tile(
                          Icons.apartment_outlined,
                          'Kelola beberapa properti',
                        ),
                        const SizedBox(height: 8),
                        const Tile(
                          Icons.phone_android_outlined,
                          'Beroperasi tanpa internet',
                        ),
                        const SizedBox(height: 18),
                        FilledButton(
                          onPressed: () => setState(() => onboarding = false),
                          child: const Text('Mulai'),
                        ),
                      ] else ...[
                        if (!s.configured) ...[
                          TextField(
                            controller: owner,
                            enabled: !busy,
                            style: const TextStyle(
                              color: charcoal,
                              fontSize: 15,
                            ),
                            textCapitalization: TextCapitalization.words,
                            decoration: const InputDecoration(
                              labelText: 'Nama pemilik',
                              hintText: 'Nama Anda (opsional)',
                              prefixIcon: Icon(Icons.person_outline_rounded),
                            ),
                          ),
                          const SizedBox(height: 10),
                          DropdownButtonFormField<String>(
                            value: salutation,
                            isExpanded: true,
                            dropdownColor: Colors.white,
                            style: const TextStyle(
                              color: charcoal,
                              fontFamily: 'Inter',
                              fontSize: 15,
                            ),
                            decoration: const InputDecoration(
                              labelText: 'Sapaan',
                            ),
                            items: salutations.entries
                                .map(
                                  (item) => DropdownMenuItem(
                                    value: item.key,
                                    child: Text(item.value),
                                  ),
                                )
                                .toList(),
                            onChanged: busy
                                ? null
                                : (value) => setState(
                                    () => salutation = value ?? 'name',
                                  ),
                          ),
                          const SizedBox(height: 10),
                        ],
                        pinField(pin, 'PIN'),
                        if (!s.configured) ...[
                          const SizedBox(height: 10),
                          pinField(confirmation, 'Ulangi PIN'),
                          const SizedBox(height: 12),
                          const Surface(
                            padding: EdgeInsets.all(12),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.info_outline,
                                  color: forest,
                                  size: 20,
                                ),
                                SizedBox(width: 9),
                                Expanded(
                                  child: Text(
                                    'Data tersimpan di HP ini. Gunakan ekspor cadangan untuk menyimpan salinan secara manual.',
                                    style: TextStyle(
                                      color: subdued,
                                      fontSize: 12,
                                      height: 1.4,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        if (error != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              error!,
                              style: const TextStyle(color: danger),
                            ),
                          ),
                        const SizedBox(height: 20),
                        FilledButton(
                          onPressed: busy ? null : submit,
                          child: Text(
                            busy
                                ? 'Memeriksa…'
                                : s.configured
                                ? 'Buka Kosman'
                                : 'Buat PIN',
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

class BrandMark extends StatelessWidget {
  const BrandMark({super.key});
  @override
  Widget build(BuildContext context) => Container(
    width: 58,
    height: 58,
    decoration: BoxDecoration(
      color: forest,
      borderRadius: BorderRadius.circular(16),
    ),
    child: const Icon(Icons.home_work_outlined, color: ivory, size: 32),
  );
}
