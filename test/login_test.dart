import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestamistas_rd/screens/login_screen.dart';
import 'package:prestamistas_rd/screens/registro_formal_screen.dart';
import 'package:prestamistas_rd/screens/registro_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> abrir(WidgetTester tester, Widget pantalla) async {
  tester.view.physicalSize = const Size(400, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: pantalla));
  await tester.pump();
}

void main() {
  group('Entrada solo con el correo', () {
    testWidgets('abre pidiendo solo el correo, sin contraseña ni registrarme', (tester) async {
      await abrir(tester, const LoginScreen());
      expect(find.text('Correo'), findsOneWidget);
      expect(find.text('Contraseña'), findsNothing);
      expect(find.text('Registrarme'), findsNothing);
      expect(find.widgetWithText(ElevatedButton, 'Entrar'), findsOneWidget);
      expect(find.text('Términos'), findsOneWidget);
      expect(find.text('Privacidad'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('sin un correo válido no sigue', (tester) async {
      await abrir(tester, const LoginScreen());
      await tester.enterText(find.byType(TextField), 'juan');
      await tester.tap(find.widgetWithText(ElevatedButton, 'Entrar'));
      await tester.pump();
      expect(find.text('Escribe un correo válido'), findsOneWidget);
    });
  });

  testWidgets('registro para probar gratis: solo nombre y WhatsApp, sin cédula', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await abrir(tester, const RegistroScreen());
    expect(find.text('Tu cédula'), findsNothing);
    expect(find.text('Cédula de frente'), findsNothing);
    expect(find.byType(TextField), findsNWidgets(2));
    expect(find.textContaining('sin cédula'), findsOneWidget);

    await tester.tap(find.text('Generar mi link'));
    await tester.pump();
    expect(find.textContaining('Escribe tu nombre'), findsOneWidget);
  });

  testWidgets('el registro formal (al comprar un plan) pide la cédula y sus dos fotos',
      (tester) async {
    await abrir(tester, const RegistroFormalScreen(prestamistaId: 'x'));
    expect(find.text('Cédula de frente'), findsOneWidget);
    expect(find.text('Cédula de atrás'), findsOneWidget);
    await tester.tap(find.text('Guardar y seguir'));
    await tester.pump();
    expect(find.textContaining('Cédula:'), findsOneWidget); // falta el número
  });

  test('registro formal: hace falta el número y las dos fotos', () {
    expect(tieneRegistroFormal({}), isFalse);
    expect(tieneRegistroFormal({'contrato_cedula': '001-0000000-1'}), isFalse);
    expect(
        tieneRegistroFormal({
          'contrato_cedula': '001-0000000-1',
          'cedula_frente_url': 'a/f.jpg',
          'cedula_reverso_url': 'a/r.jpg',
        }),
        isTrue);
  });
}
