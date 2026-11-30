import 'dart:io';
import 'dart:ui' as ui;

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kosman/data/models.dart';
import 'package:kosman/data/store.dart';
import 'package:kosman/main.dart';
import 'package:kosman/services/reminders.dart';
import 'package:kosman/services/security.dart';
import 'package:kosman/ui/agenda.dart';
import 'package:kosman/ui/assistant.dart';
import 'package:kosman/ui/assistant_bubble.dart';
import 'package:kosman/ui/components.dart';
import 'package:kosman/ui/profile.dart';
import 'package:kosman/ui/properties.dart';
import 'package:kosman/ui/session.dart';

const capture = bool.fromEnvironment('KOSMAN_PREVIEW');

Future<void> loadFonts() async {
  final inter = FontLoader('Inter');
  for (final file in ['Regular', 'SemiBold', 'Bold']) {
    inter.addFont(rootBundle.load('assets/fonts/Inter-$file.ttf'));
  }
  await inter.load();
  await (FontLoader(
    'Plus Jakarta Sans',
  )..addFont(rootBundle.load('assets/fonts/PlusJakartaSans-Bold.ttf'))).load();
  await (FontLoader(
    'MaterialIcons',
  )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
}

Future<void> preview(WidgetTester tester, GlobalKey frame, String name) async {
  if (!capture) return;
  await tester.runAsync(() async {
    final boundary =
        frame.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 2);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    await Directory('../tooling/screens').create(recursive: true);
    await File(
      '../tooling/screens/$name.png',
    ).writeAsBytes(data!.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadFonts);

  test('warna teks dan tombol mengikuti tema terang', () {
    final theme = kosmanTheme();
    expect(theme.brightness, Brightness.light);
    expect(theme.textTheme.bodyLarge!.color, charcoal);
    expect(theme.textTheme.titleMedium!.color, charcoal);
    expect(theme.inputDecorationTheme.hintStyle!.color, subdued);
    expect(theme.chipTheme.labelStyle!.fontFamily, 'Inter');
    expect(theme.snackBarTheme.contentTextStyle!.fontFamily, 'Inter');
    expect(
      theme.filledButtonTheme.style!.foregroundColor!.resolve({}),
      Colors.white,
    );
    expect(theme.filledButtonTheme.style!.backgroundColor!.resolve({}), forest);
    final nav = theme.navigationBarTheme.labelTextStyle!;
    expect(nav.resolve({WidgetState.selected})!.color, forest);
    expect(nav.resolve({})!.color, subdued);

    double contrast(Color a, Color b) {
      final x = a.computeLuminance();
      final y = b.computeLuminance();
      return ((x > y ? x : y) + .05) / ((x > y ? y : x) + .05);
    }

    expect(contrast(charcoal, ivory), greaterThan(7));
    expect(contrast(subdued, Colors.white), greaterThan(4.5));
    expect(contrast(forest, Colors.white), greaterThan(7));
    expect(contrast(warning, lightWarning), greaterThan(4.5));
  });

  testWidgets('bubble asisten mengikuti navigasi dan menepi saat mengetik', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(375, 850));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    addTearDown(tester.view.resetViewInsets);
    final db = KosmanDatabase(NativeDatabase.memory());
    addTearDown(() => tester.runAsync(db.close));
    final session = Session(Store(db), PinService(), DeviceReminders())
      ..configured = true;
    addTearDown(session.dispose);
    final frame = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: frame,
        child: SessionScope(
          session: session,
          child: MaterialApp(
            theme: kosmanTheme(),
            debugShowCheckedModeBanner: false,
            locale: const Locale('id', 'ID'),
            supportedLocales: const [Locale('id', 'ID')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: Gate(session),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final bubble = find.byTooltip(AssistantBubble.label);
    expect(bubble, findsNothing);

    session.unlocked = true;
    session.changed();
    await tester.pumpAndSettle();
    expect(bubble, findsOneWidget);
    expect(find.text('Tanya Kosman'), findsNothing);
    expect(
      tester.getBottomRight(bubble).dy,
      lessThan(tester.getTopLeft(find.byType(NavigationBar)).dy),
    );
    await preview(tester, frame, 'bubble-beranda');

    final destinations = find.byType(NavigationDestination);
    for (var i = 1; i < destinations.evaluate().length; i++) {
      await tester.tap(destinations.at(i));
      await tester.pumpAndSettle();
      expect(bubble, findsOneWidget);
    }
    await tester.tap(destinations.at(1));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tambah properti'));
    await tester.pumpAndSettle();
    expect(bubble, findsOneWidget);
    final save = find.widgetWithText(FilledButton, 'Simpan');
    expect(
      tester.getBottomRight(bubble).dy,
      lessThan(tester.getTopLeft(save).dy),
    );
    await preview(tester, frame, 'bubble-formulir');

    final name = find.widgetWithText(TextFormField, 'Nama properti');
    await tester.enterText(name, 'Kos Kenanga');
    tester.view.viewInsets = const FakeViewPadding(bottom: 320);
    await tester.pumpAndSettle();
    expect(bubble, findsNothing);
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(bubble, findsOneWidget);

    await tester.tap(bubble);
    await tester.pumpAndSettle();
    expect(find.text('Asisten Kosman'), findsOneWidget);
    expect(bubble, findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(save, findsOneWidget);
    expect(find.text('Kos Kenanga'), findsOneWidget);
    expect(bubble, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('pendaftaran terpadu dari kamar hingga cicilan pertama', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(375, 850));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final db = KosmanDatabase(NativeDatabase.memory());
    addTearDown(() => tester.runAsync(db.close));
    final store = Store(db);
    final room = (await tester.runAsync(() async {
      final p = await store.saveProperty(
        name: 'Kos Kenanga',
        address: '',
        notes: '',
      );
      return store.saveRoom(
        property: p,
        name: 'Kamar 103',
        rate: 1500000,
        notes: '',
      );
    }))!;
    final session = Session(store, PinService(), DeviceReminders())
      ..configured = true
      ..unlocked = true;
    addTearDown(session.dispose);
    final frame = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: frame,
        child: SessionScope(
          session: session,
          child: MaterialApp(
            theme: kosmanTheme(),
            debugShowCheckedModeBanner: false,
            locale: const Locale('id', 'ID'),
            supportedLocales: const [Locale('id', 'ID')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: RoomPage(room),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Daftarkan penghuni & sewa'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nama lengkap'),
      'Dina Putri',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nomor WhatsApp'),
      '081234567890',
    );
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    final duration = find.widgetWithText(ChoiceChip, '3 bulan');
    await tester.scrollUntilVisible(
      duration,
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(duration);
    await tester.pumpAndSettle();
    final end = find.widgetWithText(TextFormField, 'Hari terakhir sewa');
    await tester.scrollUntilVisible(
      end,
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      tester.widget<TextFormField>(end).controller!.text,
      endAfterMonths(today(), 3),
    );
    await preview(tester, frame, 'sewa-375');
    final partial = find.widgetWithText(ChoiceChip, 'Sebagian');
    await tester.scrollUntilVisible(
      partial,
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(partial);
    await tester.pumpAndSettle();
    final amount = find.widgetWithText(TextFormField, 'Nominal diterima');
    await tester.scrollUntilVisible(
      amount,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(amount, '500000');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Simpan penyewaan'));
    await tester.pumpAndSettle();
    final rentals = (await tester.runAsync(() => store.rentals(room: room)))!;
    final bills = (await tester.runAsync(() => store.bills()))!;
    expect(rentals.single.str('end'), endAfterMonths(today(), 3));
    expect(bills.single.num('amount'), 1500000);
    expect(bills.single.num('balance'), 1000000);
    expect(find.text('Dina Putri'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('kalender membuka calon penghuni dan menyiapkan pengingat WA', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(375, 850));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final db = KosmanDatabase(NativeDatabase.memory());
    addTearDown(() => tester.runAsync(db.close));
    final store = Store(db);
    await tester.runAsync(() async {
      final property = await store.saveProperty(
        name: 'Kos Kenanga',
        address: '',
        notes: '',
      );
      final room = await store.saveRoom(
        property: property,
        name: 'Kamar 103',
        rate: 0,
        weeklyRate: 450000,
        notes: '',
      );
      await store.saveProspect(
        name: 'Melati',
        phone: '081234567890',
        room: room,
        desired: nextDay(today()),
        visit: today(),
        notes: '',
      );
    });
    final session = Session(store, PinService(), DeviceReminders())
      ..configured = true
      ..unlocked = true;
    addTearDown(session.dispose);
    final frame = GlobalKey();
    const channel = MethodChannel('id.kosman/device');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    Uri? destination;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method != 'openWhatsApp') {
        throw PlatformException(code: 'METHOD');
      }
      destination = Uri.parse(call.arguments['uri'] as String);
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(
      RepaintBoundary(
        key: frame,
        child: SessionScope(
          session: session,
          child: MaterialApp(
            theme: kosmanTheme(),
            debugShowCheckedModeBanner: false,
            locale: const Locale('id', 'ID'),
            supportedLocales: const [Locale('id', 'ID')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: AgendaPage(date: today()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Kalender operasional'), findsOneWidget);
    final survey = find.text('Survei · Melati');
    await tester.scrollUntilVisible(
      survey,
      180,
      scrollable: find.byType(Scrollable).first,
    );
    await preview(tester, frame, 'kalender-v5-375');
    await tester.tap(survey);
    await tester.pumpAndSettle();
    expect(find.text('Detail calon penghuni'), findsOneWidget);
    await tester.tap(find.text('Ingatkan survei via WA'));
    await tester.pumpAndSettle();
    expect(find.text('Pengingat WhatsApp'), findsOneWidget);
    await tester.tap(find.text('Buka WhatsApp'));
    await tester.pumpAndSettle();
    expect(destination!.host, 'wa.me');
    expect(destination!.path, '/6281234567890');
    expect(destination!.queryParameters['text'], contains(dateLabel(today())));
    expect(tester.takeException(), isNull);
  });

  testWidgets('shortcut membaca tagihan lokal dan chat online terpisah', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(375, 850));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final db = KosmanDatabase(NativeDatabase.memory());
    addTearDown(() => tester.runAsync(db.close));
    final store = Store(db);
    await tester.runAsync(() async {
      final property = await store.saveProperty(
        name: 'Kos Kenanga',
        address: '',
        notes: '',
      );
      final room = await store.saveRoom(
        property: property,
        name: '103',
        rate: 500000,
        notes: '',
      );
      await store.registerLease(
        room: room,
        start: addDays(today(), -1),
        end: addDays(today(), 15),
        rate: 500000,
        firstAmount: 350000,
        due: addDays(today(), -1),
        name: 'Rina Putri',
        phone: '081234567890',
      );
    });
    final session = Session(store, PinService(), DeviceReminders())
      ..configured = true
      ..unlocked = true;
    addTearDown(session.dispose);
    final frame = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: frame,
        child: SessionScope(
          session: session,
          child: MaterialApp(
            theme: kosmanTheme(),
            debugShowCheckedModeBanner: false,
            locale: const Locale('id', 'ID'),
            supportedLocales: const [Locale('id', 'ID')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: const AssistantPage(),
          ),
        ),
      ),
    );
    final quickButton = find.text('Pertanyaan Cepat');
    await tester.tap(quickButton);
    await tester.pumpAndSettle();
    expect(find.text('Agenda 7 hari ke depan'), findsOneWidget);
    await preview(tester, frame, 'pertanyaan-cepat-375');
    await tester.tap(find.text('Tagihan dan pembayaran'));
    await tester.pumpAndSettle();
    final shortcut = find.widgetWithText(ListTile, 'Tagihan menunggak');
    await tester.ensureVisible(shortcut);
    await tester.tap(shortcut);
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pumpAndSettle();
    }
    expect(find.textContaining('1 tagihan menunggak'), findsOneWidget);
    expect(find.textContaining('Rina Putri · 103 ·'), findsOneWidget);
    expect(quickButton, findsOneWidget);

    final input = find.byType(TextField);
    await tester.enterText(input, 'Cek tagihan Rina Putri');
    await tester.tap(find.widgetWithText(ChoiceChip, 'Chat Bebas · Online'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Buka Chat Bebas'));
    await tester.pumpAndSettle();
    expect(quickButton, findsNothing);
    expect(find.textContaining('Rina Putri'), findsNothing);
    expect(tester.widget<TextField>(input).controller!.text, isEmpty);
    await tester.enterText(input, 'Beri ide promosi');
    await tester.tap(find.widgetWithText(ChoiceChip, 'Data Kos · Offline'));
    await tester.pumpAndSettle();
    expect(quickButton, findsOneWidget);
    expect(
      tester.widget<TextField>(input).controller!.text,
      'Cek tagihan Rina Putri',
    );
    expect(find.textContaining('1 tagihan menunggak'), findsOneWidget);
    expect(find.text('Beri ide promosi'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final width in [375.0, 1440.0]) {
    testWidgets(
      'navigasi, onboarding dan properti pada lebar ${width.toInt()}',
      (tester) async {
        await tester.binding.setSurfaceSize(Size(width, 850));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final db = KosmanDatabase(NativeDatabase.memory());
        await tester.runAsync(() => db.customSelect('SELECT 1').get());
        addTearDown(() => tester.runAsync(db.close));
        final session = Session(Store(db), PinService(), DeviceReminders());
        addTearDown(session.dispose);
        final frame = GlobalKey();

        await tester.pumpWidget(
          RepaintBoundary(
            key: frame,
            child: SessionScope(
              session: session,
              child: MaterialApp(
                theme: kosmanTheme(),
                debugShowCheckedModeBanner: false,
                locale: const Locale('id', 'ID'),
                supportedLocales: const [Locale('id', 'ID')],
                localizationsDelegates: GlobalMaterialLocalizations.delegates,
                home: Gate(session),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Mulai'), findsOneWidget);
        await tester.tap(find.text('Mulai'));
        await tester.pumpAndSettle();
        expect(find.text('Ulangi PIN'), findsOneWidget);
        expect(find.text('Nama pemilik'), findsOneWidget);
        expect(find.text('Sapaan'), findsOneWidget);
        await preview(tester, frame, 'pin-${width.toInt()}');

        session.configured = true;
        session.unlocked = true;
        session.changed();
        await tester.pumpAndSettle();
        expect(find.text('Ringkasan kos'), findsOneWidget);
        expect(find.text('Kondisi kamar'), findsOneWidget);

        await tester.tap(find.text('Atur nama pemilik'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Nama pemilik'),
          'Hendra Wijaya',
        );
        await tester.tap(find.text('Nama saja'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Bapak').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Simpan'));
        await tester.pumpAndSettle();
        expect(find.text('Bapak Hendra Wijaya'), findsOneWidget);
        expect(
          (await tester.runAsync(() => OwnerProfile.read(session)))!.salutation,
          'bapak',
        );
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        await preview(tester, frame, 'beranda-kosong-${width.toInt()}');

        await tester.tap(find.text('Properti'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Tambah properti'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Nama properti'),
          'Kos Kenanga',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Alamat'),
          'Jl. Kenanga No. 5, Surabaya',
        );
        await tester.pumpAndSettle();
        await preview(tester, frame, 'form-${width.toInt()}');
        await tester.tap(find.text('Simpan'));
        await tester.pumpAndSettle();
        expect(find.text('Kos Kenanga'), findsOneWidget);

        await tester.tap(find.text('Kos Kenanga'));
        await tester.pumpAndSettle();
        expect(find.text('Detail properti'), findsOneWidget);
        expect(find.text('Belum ada kamar'), findsOneWidget);
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();

        final store = session.store;
        await tester.runAsync(() async {
          final property = (await store.properties()).single.id;
          final renter = await store.saveTenant(
            name: 'Raka Pratama',
            phone: '08123456789',
            emergency: '',
            notes: '',
          );
          final room = await store.saveRoom(
            property: property,
            name: 'Kamar 101',
            rate: 1750000,
            notes: 'AC',
          );
          await store.saveRoom(
            property: property,
            name: 'Kamar 102',
            rate: 1500000,
            notes: '',
          );
          final rental = await store.createRental(
            tenant: renter,
            room: room,
            start: today(),
            end: day(DateTime.now().add(const Duration(days: 20))),
            rate: 1750000,
          );
          final bill = await store.createBill(
            rental: rental,
            period: monthNow(),
            due: today(),
            amount: 1750000,
          );
          await store.pay(
            bill: bill,
            amount: 750000,
            date: today(),
            method: 'Transfer',
          );
        });
        session.changed();
        await tester.pumpAndSettle();
        expect(find.text('50% terisi'), findsOneWidget);
        await preview(tester, frame, 'properti-${width.toInt()}');
        await tester.tap(find.widgetWithText(ChoiceChip, 'Tersedia'));
        await tester.pumpAndSettle();
        expect(find.text('Kos Kenanga'), findsOneWidget);

        await tester.tap(find.text('Penghuni'));
        await tester.pumpAndSettle();
        expect(find.text('Raka Pratama'), findsOneWidget);
        await preview(tester, frame, 'penghuni-${width.toInt()}');
        await tester.enterText(find.byType(TextField).first, 'Tidak ditemukan');
        await tester.pumpAndSettle();
        expect(find.text('Penghuni tidak ditemukan'), findsOneWidget);

        await tester.tap(find.text('Keuangan'));
        await tester.pumpAndSettle();
        expect(find.text('Saldo kas keseluruhan'), findsOneWidget);
        expect(find.text('Rp 750.000'), findsWidgets);
        await preview(tester, frame, 'keuangan-${width.toInt()}');
        await tester.scrollUntilVisible(
          find.text('Arus pemasukan & pengeluaran'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(find.text('Arus pemasukan & pengeluaran'), findsOneWidget);
        await preview(tester, frame, 'grafik-${width.toInt()}');

        await tester.tap(find.text('Beranda'));
        await tester.pumpAndSettle();
        expect(find.text('Bapak Hendra Wijaya'), findsOneWidget);
        expect(find.text('50% terisi'), findsOneWidget);
        await preview(tester, frame, 'beranda-${width.toInt()}');
        expect(tester.takeException(), isNull);
      },
    );
  }
}
