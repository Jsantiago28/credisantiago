import 'package:flutter/material.dart';

import '../logic/planes.dart';
import '../services/supabase_service.dart';
import '../theme/app_theme.dart';
import '../widgets/contacto.dart';
import '../widgets/ui.dart';

/// Carga lo que necesitan las pantallas de planes: mi perfil, los planes,
/// los ajustes (WhatsApp de soporte, cómo pagar) y cuántos clientes tengo.
Future<({Map<String, dynamic> perfil, List<Map<String, dynamic>> planes, Map<String, dynamic>? ajustes, EstadoPlan estado})>
    _cargarPlanes() async {
  final s = SupabaseService.instance;
  final perfil = await s.obtenerMiPerfil();
  if (perfil == null) throw Exception('No se encontró tu perfil');
  final planes = await s.obtenerPlanes();
  final ajustes = await s.obtenerAjustes();
  final clientes = await s.contarClientes(perfil['id'] as String);
  return (
    perfil: perfil,
    planes: planes,
    ajustes: ajustes,
    estado: estadoPlan(perfil: perfil, planes: planes, clientes: clientes, hoy: DateTime.now()),
  );
}

/// Lo que cuesta la app (16-12-2026: se vende completa, pago único). Sale
/// del plan "Comprada" (premium) en la base de datos; si no, este.
const precioAppPorDefecto = 8700;

/// Lo que incluye la compra.
const incluyeLaCompra = [
  'La app completa: clientes y cobradores sin límite',
  'Con el nombre y el logo de tu negocio',
  'Tu propio dominio y el hosting gratis el primer año',
  '3 meses de soporte por WhatsApp',
  'Te la dejamos instalada y lista para usar',
  'Copia de seguridad diaria de tus datos',
];

/// Aviso cuando la prueba no deja agregar más clientes.
Future<void> avisarLimitePlan(BuildContext context, LimitePlan e) {
  return showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: AppColors.surface,
      title: Text(e.limite == 0 ? 'Cuenta en revisión' : 'Llegaste a los ${e.limite} clientes de la prueba'),
      content: Text(e.limite == 0
          ? 'Tu cuenta todavía no está aprobada. Cuando el administrador la apruebe podrás agregar clientes.'
          : '¡Tu negocio está creciendo! Compra la app y agrega todos los clientes que quieras, '
              'con tu nombre y tu logo.'),
      actions: [
        TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Ahora no')),
        if (e.limite > 0)
          TextButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PlanesScreen()));
            },
            child: const Text('Comprar la app'),
          ),
      ],
    ),
  );
}

/// Tarjeta de la prueba o de la app comprada (en Perfil).
class TarjetaMiPlan extends StatefulWidget {
  const TarjetaMiPlan({super.key});

  @override
  State<TarjetaMiPlan> createState() => _TarjetaMiPlanState();
}

class _TarjetaMiPlanState extends State<TarjetaMiPlan> {
  late Future<EstadoPlan> _estado = _cargar();

  Future<EstadoPlan> _cargar() async => (await _cargarPlanes()).estado;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<EstadoPlan>(
      future: _estado,
      builder: (context, snap) {
        final e = snap.data;
        if (e == null) {
          return snap.hasError
              ? const SizedBox.shrink()
              : const Panel(child: Center(child: CircularProgressIndicator()));
        }
        final comprada = e.planId != 'gratis';
        return Panel(
          borde: (comprada || e.puedeAgregar ? AppColors.green : AppColors.amber).withValues(alpha: 0.5),
          onTap: () async {
            await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PlanesScreen()));
            setState(() => _estado = _cargar());
          },
          child: Row(
            children: [
              Icon(comprada ? Icons.verified_rounded : Icons.workspace_premium_rounded,
                  color: comprada || e.puedeAgregar ? AppColors.green : AppColors.amber, size: 32),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(comprada ? 'App comprada' : 'Estás probando la app',
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                    Text(
                      e.limite == null
                          ? '${e.usados} clientes · sin límite'
                          : '${e.usados} de ${e.limite} clientes',
                      style: TextStyle(color: AppColors.grey),
                    ),
                  ],
                ),
              ),
              if (!comprada) Text('Comprar', style: TextStyle(color: AppColors.green)),
              Icon(Icons.chevron_right, color: AppColors.green),
            ],
          ),
        );
      },
    );
  }
}

/// Comprar la app: la oferta (pago único), lo que incluye y el botón para
/// escribir por WhatsApp. La cuenta para pagar la manda el administrador
/// (o las instrucciones de pago, si están publicadas en Admin → Ajustes).
class PlanesScreen extends StatefulWidget {
  const PlanesScreen({super.key});

  @override
  State<PlanesScreen> createState() => _PlanesScreenState();
}

class _PlanesScreenState extends State<PlanesScreen> {
  late final _datos = _cargarPlanes();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Comprar la app')),
      body: FutureBuilder(
        future: _datos,
        builder: (context, snap) {
          if (snap.hasError) {
            return Vacio(icono: Icons.cloud_off, texto: 'No pudimos cargar la oferta.\n${snap.error}');
          }
          final d = snap.data;
          if (d == null) return const Center(child: CircularProgressIndicator());
          final soporte = d.ajustes?['whatsapp_soporte'] as String?;
          final instrucciones = (d.ajustes?['instrucciones_pago'] as String?)?.trim();
          final comprada = d.estado.planId != 'gratis';
          final precio = (d.planes.firstWhere((p) => p['id'] == 'premium',
                  orElse: () => const {})['precio_mensual'] as num?) ??
              precioAppPorDefecto;
          final nombre = (d.perfil['nombre'] as String?) ?? '';

          Future<void> escribir() async {
            if (soporte == null || soporte.trim().isEmpty) {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                  content: Text('Falta el WhatsApp de soporte (Admin → Ajustes).')));
              return;
            }
            await abrirWhatsApp(
              context,
              soporte,
              comprada
                  ? 'Hola, soy $nombre. Necesito ayuda con mi app.'
                  : 'Hola, soy $nombre. Estoy probando CrediGestor y la quiero comprar '
                      'por ${rd(precio)} con el nombre y el logo de mi negocio. ¿Cómo hacemos?',
            );
          }

          if (comprada) {
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                Icon(Icons.verified_rounded, color: AppColors.green, size: 64),
                const SizedBox(height: 8),
                const Text('Tu app está comprada',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text('Tienes ${d.estado.usados} clientes, sin límite. ¡Gracias por tu confianza!',
                    textAlign: TextAlign.center, style: TextStyle(color: AppColors.grey)),
                const SizedBox(height: 20),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(backgroundColor: verdeWhatsApp),
                  onPressed: escribir,
                  icon: const Icon(Icons.chat_rounded),
                  label: const Text('Escribir a soporte'),
                ),
              ],
            );
          }

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              Text('Usas ${d.estado.usados} de ${d.estado.limite ?? 10} clientes de la prueba.',
                  style: TextStyle(color: AppColors.grey)),
              const SizedBox(height: 12),
              Panel(
                borde: AppColors.green,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Align(alignment: Alignment.centerLeft, child: Pildora('OFERTA DE LANZAMIENTO')),
                    const SizedBox(height: 10),
                    const Text('Tu propia app de préstamos, con el nombre de tu negocio',
                        style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 10),
                    Text(rd(precio),
                        style: TextStyle(
                            fontSize: 36, fontWeight: FontWeight.w900, color: AppColors.green)),
                    Text('Un solo pago. Sin mensualidades.',
                        style: TextStyle(color: AppColors.grey, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 14),
                    for (final linea in incluyeLaCompra)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.check_circle_rounded, color: AppColors.green, size: 20),
                            const SizedBox(width: 10),
                            Expanded(child: Text(linea)),
                          ],
                        ),
                      ),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                          backgroundColor: verdeWhatsApp,
                          padding: const EdgeInsets.symmetric(vertical: 14)),
                      onPressed: escribir,
                      icon: const Icon(Icons.chat_rounded),
                      label: const Text('¡La quiero! Escribir por WhatsApp',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              const Text('¿Por qué ahora?', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              const Panel(
                child: Text(
                  'Cada día sin control es dinero en la calle que no sabes si vuelve. '
                  'Con tu app sabes quién te debe, quién está atrasado y cuánto has ganado, '
                  'y tus clientes ven un negocio serio, con tu nombre y tu logo. '
                  'Pagas una sola vez y la app es tuya, sin mensualidades. '
                  'El precio de oferta es por tiempo limitado.',
                ),
              ),
              if (instrucciones?.isNotEmpty == true) ...[
                const SizedBox(height: 16),
                const Text('Cómo pagar', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                Panel(child: SelectableText(instrucciones!)),
              ],
              const SizedBox(height: 12),
              Text(
                'Después de los 3 meses de soporte, los cambios a la medida y el mantenimiento '
                'se cotizan aparte.',
                style: TextStyle(color: AppColors.grey, fontSize: 12),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Cómo se pagó un plan.
const metodosPagoPlan = {
  'transferencia': 'Transferencia',
  'deposito': 'Depósito',
  'efectivo': 'Efectivo',
};

/// Un pago de plan: fecha, plan y meses, cómo se pagó, monto y hasta
/// cuándo quedó. [conNombre] muestra de quién es (para el admin).
class FilaPagoPlan extends StatelessWidget {
  final Map<String, dynamic> pago;
  final bool conNombre;
  final VoidCallback? onBorrar;
  const FilaPagoPlan(this.pago, {super.key, this.conNombre = true, this.onBorrar});

  @override
  Widget build(BuildContext context) {
    final fecha = DateTime.tryParse(pago['created_at'] as String? ?? '')?.toLocal();
    final hasta = DateTime.tryParse(pago['vence_despues'] as String? ?? '');
    final nombre = (pago['profiles'] as Map?)?['nombre'] as String?;
    final nota = pago['nota'] as String?;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
              switch (pago['metodo']) {
                'efectivo' => Icons.payments_rounded,
                'premio' => Icons.card_giftcard_rounded,
                _ => Icons.account_balance_rounded,
              },
              size: 20, color: AppColors.green),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  [
                    if (conNombre && nombre != null) nombre,
                    'Plan ${pago['plan']} · ${nombrePeriodoPlan((pago['meses'] as num?)?.toInt() ?? 1)}',
                  ].join(' — '),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(
                  [
                    if (fecha != null) fechaLarga(fecha),
                    pago['metodo'] == 'premio'
                        ? 'Premio por invitar'
                        : metodosPagoPlan[pago['metodo']] ?? '${pago['metodo']}',
                    if (hasta != null) 'hasta el ${fechaLarga(hasta)}',
                  ].join(' · '),
                  style: TextStyle(color: AppColors.grey, fontSize: 12),
                ),
                if (nota != null && nota.isNotEmpty)
                  Text(nota, style: TextStyle(color: AppColors.grey, fontSize: 12)),
              ],
            ),
          ),
          Text(rd((pago['monto'] as num?) ?? 0), style: const TextStyle(fontWeight: FontWeight.w800)),
          if (onBorrar != null)
            IconButton(
              tooltip: 'Borrar (registrado por error)',
              visualDensity: VisualDensity.compact,
              icon: Icon(Icons.delete_outline, size: 18, color: AppColors.grey),
              onPressed: onBorrar,
            ),
        ],
      ),
    );
  }
}

/// Lo que ve un prestamista nuevo mientras el administrador no lo aprueba.
class CuentaEnRevisionScreen extends StatelessWidget {
  final Map<String, dynamic> perfil;
  final VoidCallback onRecargar;
  const CuentaEnRevisionScreen({super.key, required this.perfil, required this.onRecargar});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.hourglass_top_rounded, color: AppColors.amber, size: 64),
                  const SizedBox(height: 16),
                  const Text('Tu cuenta está en revisión',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  Text(
                    'Hola ${(perfil['nombre'] as String? ?? '').split(' ').first}. '
                    'El administrador tiene que aprobar tu cuenta antes de que puedas usar la app. '
                    'Te avisará cuando esté lista.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.grey),
                  ),
                  const SizedBox(height: 24),
                  FutureBuilder<Map<String, dynamic>?>(
                    future: SupabaseService.instance.obtenerAjustes(),
                    builder: (context, snap) {
                      final soporte = snap.data?['whatsapp_soporte'] as String?;
                      if (soporte == null || soporte.isEmpty) return const SizedBox.shrink();
                      return ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(backgroundColor: verdeWhatsApp),
                        onPressed: () => abrirWhatsApp(context, soporte,
                            'Hola, soy ${perfil['nombre']}. Me registré en CrediGestor y espero la aprobación de mi cuenta.'),
                        icon: const Icon(Icons.chat_rounded),
                        label: const Text('Escribir al administrador'),
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: onRecargar,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Ya me aprobaron'),
                  ),
                  TextButton(
                    onPressed: () => SupabaseService.instance.cerrarSesion(),
                    child: const Text('Cerrar sesión'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
