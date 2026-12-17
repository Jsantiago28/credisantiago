import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:prestamistas_rd/logic/calculo_prestamo.dart' as calc;
import 'package:prestamistas_rd/logic/clientes_demo.dart';

void main() {
  final ahora = DateTime(2026, 12, 16, 15, 30);
  final d = armarClientesDemo('jefe', ahora, azar: Random(1));

  test('6 clientes de ejemplo, marcados y con un préstamo cada uno', () {
    expect(d.clientes, hasLength(cantidadClientesDemo));
    expect(d.clientes.every((c) => c['es_demo'] == true && c['prestamista_id'] == 'jefe'), isTrue);
    expect(d.clientes.every((c) => (c['nombre'] as String).contains('(ejemplo)')), isTrue);
    expect(d.prestamos, hasLength(cantidadClientesDemo));
    final ids = {for (final c in d.clientes) c['id']};
    expect(d.prestamos.every((p) => ids.contains(p['cliente_id'])), isTrue);
  });

  test('ids distintos y con forma de uuid', () {
    final todos = [...d.clientes, ...d.prestamos, ...d.pagos].map((f) => f['id']).toList();
    expect(todos.toSet(), hasLength(todos.length));
    final uuid = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$');
    expect(todos.every((id) => uuid.hasMatch(id as String)), isTrue);
  });

  test('hay cobros, ninguno en el futuro, y uno de ellos va atrasado', () {
    expect(d.pagos, isNotEmpty);
    expect(
        d.pagos.every((p) => !DateTime.parse(p['fecha_pago'] as String)
            .isAfter(ahora.add(const Duration(hours: 5)))),
        isTrue);
    final atrasados = d.prestamos.where((p) {
      final pagos = [
        for (final x in d.pagos)
          if (x['prestamo_id'] == p['id'])
            calc.PagoRegistrado(
                fecha: DateTime.parse(x['fecha_pago'] as String),
                monto: (x['monto'] as num).toDouble(),
                montoMora: (x['monto_mora'] as num).toDouble())
      ];
      return calc.estadoPrestamo(p, pagos, ahora).moraPendiente > 0;
    });
    expect(atrasados, isNotEmpty);
  });
}
