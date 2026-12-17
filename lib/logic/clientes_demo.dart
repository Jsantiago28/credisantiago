/// Clientes de ejemplo para una cuenta nueva (16-12-2026): 6 clientes con
/// su préstamo y sus cobros, para que quien prueba la app vea cómo se ve con
/// clientes (al día, atrasado, que paga a medias...). Van marcados con
/// es_demo: no cuentan para los 10 clientes de la prueba.
///
/// Los préstamos y cobros salen de calculo_prestamo.dart (lo mismo que usa
/// la app), así cuotas, mora y balances cuadran. Nada es de personas reales:
/// cédulas 999-..., teléfonos 809-555-...
library;

import 'dart:math';

import 'calculo_prestamo.dart' as calc;

/// Cuántos clientes de ejemplo se crean (la base de datos permite 6).
const cantidadClientesDemo = 6;

/// Lo que se guarda: las filas de clientes, préstamos y cobros.
typedef DatosDemo = ({
  List<Map<String, dynamic>> clientes,
  List<Map<String, dynamic>> prestamos,
  List<Map<String, dynamic>> pagos,
});

enum _Conducta { puntual, atrasado, parcial }

/// (nombre, trabajo, monto, tasa mensual, frecuencia, días de plazo, tipo,
/// cómo paga, días desde el desembolso)
const _ejemplos = [
  ('María Rodríguez (ejemplo)', 'Colmado La Esquina', 5000.0, 20.0, 'diario', 40,
      calc.TipoInteres.fijo, _Conducta.puntual, 18),
  ('José Peña (ejemplo)', 'Motoconcho', 8000.0, 20.0, 'diario', 45, calc.TipoInteres.fijo,
      _Conducta.atrasado, 30),
  ('Ana Tavárez (ejemplo)', 'Salón de belleza propio', 10000.0, 15.0, 'semanal', 84,
      calc.TipoInteres.saldo, _Conducta.puntual, 35),
  ('Luis Almonte (ejemplo)', 'Taller de motores', 15000.0, 15.0, 'semanal', 84,
      calc.TipoInteres.saldo, _Conducta.parcial, 49),
  ('Carmen Batista (ejemplo)', 'Zona Franca Santiago', 20000.0, 10.0, 'quincenal', 180,
      calc.TipoInteres.saldo, _Conducta.puntual, 60),
  ('Ramón Germán (ejemplo)', 'Ferretería', 25000.0, 10.0, 'mensual', 180,
      calc.TipoInteres.reditos, _Conducta.puntual, 75),
];

/// Un id nuevo (uuid v4).
String _uuid(Random r) {
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-'
      '${h.substring(16, 20)}-${h.substring(20)}';
}

/// Fecha y hora de República Dominicana (UTC-4, sin horario de verano).
String _ts(DateTime f) => '${f.toIso8601String().substring(0, 19)}-04:00';

/// Arma los clientes de ejemplo de [prestamistaId] con fechas alrededor de
/// [ahora]. [azar] solo para las pruebas (mismo resultado cada vez).
DatosDemo armarClientesDemo(String prestamistaId, DateTime ahora, {Random? azar}) {
  final r = azar ?? Random();
  final ids = azar ?? Random.secure();
  final hoyDia = DateTime(ahora.year, ahora.month, ahora.day);
  DateTime dia(int desdeHoy) => hoyDia.add(Duration(days: desdeHoy));
  // Una hora del día para un cobro; si es hoy, antes de ahora.
  DateTime hora(DateTime d) {
    final tope = d == hoyDia ? max(9, ahora.hour) : 18;
    return DateTime(d.year, d.month, d.day, 8 + r.nextInt(max(1, tope - 8)), r.nextInt(60));
  }

  final clientes = <Map<String, dynamic>>[];
  final prestamos = <Map<String, dynamic>>[];
  final pagos = <Map<String, dynamic>>[];

  for (var i = 0; i < _ejemplos.length; i++) {
    final (nombre, trabajo, monto, tasa, frec, dias, tipo, conducta, hace) = _ejemplos[i];
    final n = (i + 1).toString().padLeft(2, '0');
    final clienteId = _uuid(ids);
    clientes.add({
      'id': clienteId,
      'prestamista_id': prestamistaId,
      'nombre': nombre,
      'cedula': '999-00000$n-$i',
      'telefono': '809-555-01$n',
      'direccion': 'C/ ${1 + r.nextInt(40)} #${1 + r.nextInt(90)}, Santiago',
      'trabajo_lugar': trabajo,
      'ingreso_mensual': (15 + r.nextInt(25)) * 1000,
      'tipo_vivienda': r.nextBool() ? 'propia' : 'alquilada',
      'metodo_cobro': 'efectivo',
      'es_demo': true,
    });

    final plan = calc.calcularPlan(
        monto: monto, tasaInteresMensual: tasa, diasPlazo: dias, frecuencia: frec, tipo: tipo);
    final desembolso = dia(-hace);
    final datos = <String, dynamic>{
      'monto': monto,
      'tasa_interes': calc.redondearTasa(tasa),
      'cuota': plan.cuota,
      'cantidad_cuotas': plan.cantidadCuotas,
      'monto_total': plan.montoTotal,
      'mora_diaria': frec == 'diario' ? 2 : 1,
      'dias_gracia': frec == 'diario' ? 1 : 2,
      'frecuencia': frec,
      'tipo_interes': tipo.valor,
      'fecha_desembolso': calc.fechaSql(desembolso),
      'estado': 'en_calle',
    };

    // Los cobros según cómo paga, con el reparto de mora de la app.
    final cobros = <calc.PagoRegistrado>[];
    final cronograma = calc.generarCronograma(prestamo: datos, totalPagado: 0);
    final vencidas = [
      for (final c in cronograma)
        if (!(c['fecha'] as DateTime).isAfter(hoyDia)) c
    ];
    final dejaDePagar = conducta == _Conducta.atrasado ? 3 : 0;
    for (var k = 0; k < vencidas.length - dejaDePagar; k++) {
      final fecha = vencidas[k]['fecha'] as DateTime;
      // Hoy: unos ya pagaron y otros no.
      if (fecha == hoyDia && i.isEven) continue;
      final cuando = hora(fecha);
      final estado = calc.estadoPrestamo(datos, cobros, cuando);
      var aCobrar = calc.proximaCuotaPorCobrar(estado).ceilToDouble();
      if (aCobrar <= 0) continue;
      if (conducta == _Conducta.parcial && k.isOdd) aCobrar = (aCobrar / 2).roundToDouble();
      final metodo = r.nextInt(5) == 0 ? 'transferencia' : 'efectivo';
      cobros.add(calc.PagoRegistrado(
          fecha: cuando,
          monto: aCobrar,
          montoMora: calc.repartirPago(estado, aCobrar).mora,
          metodo: metodo));
    }

    final prestamoId = _uuid(ids);
    final estado = calc.estadoPrestamo(datos, cobros, ahora);
    prestamos.add({
      'id': prestamoId,
      'prestamista_id': prestamistaId,
      'cliente_id': clienteId,
      ...datos,
      'proximo_pago': estado.proximoPago == null ? null : calc.fechaSql(estado.proximoPago!),
      'estado': estado.saldado ? 'pagado' : 'en_calle',
      'created_at': _ts(desembolso.add(const Duration(hours: 9))),
    });
    for (final c in cobros) {
      pagos.add({
        'id': _uuid(ids),
        'prestamo_id': prestamoId,
        'prestamista_id': prestamistaId,
        'monto': c.monto,
        'monto_mora': c.montoMora,
        'descuento': 0,
        'metodo': c.metodo,
        'fecha_pago': _ts(c.fecha),
        'created_at': _ts(c.fecha),
      });
    }
  }
  // En orden de fecha, así los números de recibo van seguidos.
  pagos.sort((a, b) => (a['fecha_pago'] as String).compareTo(b['fecha_pago'] as String));
  return (clientes: clientes, prestamos: prestamos, pagos: pagos);
}
