import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ble.dart';
import 'main.dart';
import 'model.dart';
import 'updates.dart';
import 'favorites.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'dart:io' show Platform;

// ───────────── Buscando / conectando ─────────────
class ConnectPage extends StatelessWidget {
  const ConnectPage({super.key});
  @override
  Widget build(BuildContext context) {
    final p = ble.phase;
    final (IconData icon, String title, String detail) = switch (p) {
      Phase.bluetoothOff => (Icons.bluetooth_disabled, 'Bluetooth apagado', 'Activa el Bluetooth del móvil.'),
      Phase.noPermission => (
          Icons.lock_outline,
          'Falta el permiso de Bluetooth',
          'Permite «Dispositivos cercanos» a la app en los ajustes del móvil.'
        ),
      Phase.oldFirmware => (
          Icons.warning_amber,
          'Actualiza la pantalla',
          'Esta pantalla lleva un programa sin conexión con la app. Carga VESC_Display_App.'
        ),
      Phase.connecting => (Icons.bluetooth_searching, 'Conectando…', 'Si el móvil pide emparejar, acepta.'),
      _ => (Icons.bluetooth_searching, 'Buscando la pantalla', 'Enciende el patinete y acerca el móvil.'),
    };
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            children: [
              const Spacer(),
              Icon(icon, size: 64, color: teal),
              const SizedBox(height: 18),
              Text(title, style: Theme.of(context).textTheme.headlineSmall, textAlign: TextAlign.center),
              const SizedBox(height: 10),
              Text(detail, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70)),
              const SizedBox(height: 22),
              if (p == Phase.searching || p == Phase.connecting) const CircularProgressIndicator(),
              const Spacer(),
              OutlinedButton(onPressed: ble.retry, child: const Text('Buscar otra vez')),
            ],
          ),
        ),
      ),
    );
  }
}

// ───────────── PIN ─────────────
class PinPage extends StatefulWidget {
  const PinPage({super.key});
  @override
  State<PinPage> createState() => _PinPageState();
}

class _PinPageState extends State<PinPage> {
  final c = TextEditingController();
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            children: [
              const Spacer(),
              const Icon(Icons.lock, size: 54, color: orange),
              const SizedBox(height: 16),
              Text('PIN de la pantalla', style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 6),
              const Text('El mismo que pide para entrar en Ajustes.', style: TextStyle(color: Colors.white70)),
              const SizedBox(height: 20),
              SizedBox(
                width: 200,
                child: TextField(
                  controller: c,
                  autofocus: true,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  maxLength: 4,
                  style: const TextStyle(fontSize: 32, fontWeight: FontWeight.bold, letterSpacing: 12),
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(counterText: '', border: OutlineInputBorder()),
                  onChanged: (v) {
                    if (v.length == 4) {
                      ble.unlock(v);
                      c.clear();
                    }
                  },
                ),
              ),
              if (ble.pinError != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(ble.pinError!, style: const TextStyle(color: red)),
                ),
              const Spacer(flex: 2),
            ],
          ),
        ),
      ),
    );
  }
}

// ───────────── En vivo ─────────────
class LivePage extends StatefulWidget {
  const LivePage({super.key});
  @override
  State<LivePage> createState() => _LivePageState();
}

class _LivePageState extends State<LivePage> {
  @override
  void initState() {
    super.initState();
    ble.setLive(true);
  }

  @override
  void dispose() {
    ble.setLive(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = ble.live ?? Live();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('En vivo', style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Center(child: SizedBox(width: 240, height: 220, child: CustomPaint(painter: _Gauge(l.speed / 60), child: _speed(l)))),
        const SizedBox(height: 8),
        Row(
          children: List.generate(3, (m) {
            final on = l.mode == m;
            return Expanded(
              child: Padding(
                padding: EdgeInsets.only(left: m == 0 ? 0 : 8),
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    backgroundColor: on ? modeColors[m].withValues(alpha: 0.2) : card,
                    side: BorderSide(color: on ? modeColors[m] : Colors.transparent, width: 2),
                    foregroundColor: on ? modeColors[m] : Colors.white60,
                  ),
                  onPressed: () => ble.setMode(m),
                  child: Text(modeNames[m], style: const TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
            );
          }),
        ),
        const SizedBox(height: 12),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 1.7,
          children: [
            _tile('Batería', '${l.pct}', '%', color: l.pct < 15 ? red : green, sub: '${Fmt.one(l.volts)} V'),
            _tile('Autonomía', Fmt.one(l.range), 'km', sub: '${Fmt.one(l.whkm)} Wh/km'),
            _tile('Motor', '${l.tMotor}', '°C', color: l.tMotor >= 90 ? red : null),
            _tile('Controlador', '${l.tFet}', '°C', color: l.tFet >= 75 ? red : null),
            _tile('Viaje', l.trip.toStringAsFixed(2), 'km'),
            _tile('Cuentakilómetros', Fmt.one(l.odo), 'km'),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 16, alignment: WrapAlignment.center, children: [
          _dot(l.online ? 'VESC conectado (${l.vescs})' : 'Sin VESC', l.online),
          _dot(l.wifi ? 'Wi-Fi' : 'Sin Wi-Fi', l.wifi),
          if (l.locked) _dot('Bloqueada', false),
        ]),
        if (l.fault != 0)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text('Fallo del VESC activo (código ${l.fault})',
                textAlign: TextAlign.center, style: const TextStyle(color: red, fontWeight: FontWeight.bold)),
          ),
        if (ble.cfg.ver.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text('Pantalla v${ble.cfg.ver}', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white38)),
          ),
      ],
    );
  }

  Widget _speed(Live l) => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('${l.speed.round()}', style: const TextStyle(fontSize: 84, fontWeight: FontWeight.bold, height: 1)),
          const Text('km/h', style: TextStyle(color: Colors.white60)),
          const SizedBox(height: 4),
          Text('${l.kw.toStringAsFixed(1)} kW', style: const TextStyle(color: orange, fontWeight: FontWeight.bold)),
        ]),
      );

  Widget _tile(String label, String value, String unit, {Color? color, String? sub}) => Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(label, style: const TextStyle(color: Colors.white60, fontSize: 13)),
            Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
              Text(value, style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: color)),
              const SizedBox(width: 4),
              Text(unit, style: const TextStyle(color: Colors.white60)),
            ]),
            if (sub != null) Text(sub, style: const TextStyle(color: Colors.white54, fontSize: 12)),
          ]),
        ),
      );

  Widget _dot(String t, bool ok) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.circle, size: 9, color: ok ? green : Colors.grey),
        const SizedBox(width: 6),
        Text(t, style: const TextStyle(color: Colors.white60, fontSize: 13)),
      ]);
}

class _Gauge extends CustomPainter {
  final double f;
  _Gauge(this.f);
  @override
  void paint(Canvas c, Size s) {
    final r = Rect.fromCircle(center: Offset(s.width / 2, s.height / 2 + 10), radius: math.min(s.width, s.height) / 2 - 8);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 16
      ..strokeCap = StrokeCap.round;
    c.drawArc(r, math.pi * 0.75, math.pi * 1.5, false, p..color = Colors.white10);
    c.drawArc(r, math.pi * 0.75, math.pi * 1.5 * f.clamp(0, 1), false, p..color = teal);
  }

  @override
  bool shouldRepaint(_Gauge o) => o.f != f;
}

// ───────────── Ajustes ─────────────
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late Settings s = ble.cfg.copy();
  int seen = ble.cfgRev;
  final pinC = TextEditingController();
  late final ssid = [TextEditingController(text: ble.cfg.wifi[0]), TextEditingController(text: ble.cfg.wifi[1])];
  final pass = [TextEditingController(), TextEditingController()];

  @override
  Widget build(BuildContext context) {
    if (seen != ble.cfgRev) {
      seen = ble.cfgRev;
      s = ble.cfg.copy();
      for (var i = 0; i < 2; i++) {
        ssid[i].text = ble.cfg.wifi[i];
      }
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('Ajustes', style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold)),
        const UpdatesCard(),
        const FavoritesCard(),
        const BootImageCard(),
        _head('Patinete'),
        Card(
          child: Column(children: [
            _step('Pares de polos', '${s.poles}', () => s.poles = math.max(1, s.poles - 1), () => s.poles = math.min(50, s.poles + 1)),
            _step('Rueda', '${s.wheel.toStringAsFixed(1)}"', () => s.wheel = math.max(4, s.wheel - 0.5),
                () => s.wheel = math.min(30, s.wheel + 0.5)),
            _step('Celdas en serie', '${s.series}S', () => s.series = math.max(3, s.series - 1),
                () => s.series = math.min(30, s.series + 1)),
            _step('Capacidad', '${s.cap} Ah', () => s.cap = math.max(2, s.cap - 1), () => s.cap = math.min(200, s.cap + 1)),
          ]),
        ),
        _foot('Polos = imanes del motor ÷ 2. La velocidad, la distancia y la autonomía salen de estos valores.'),
        Card(
          child: Column(children: [
            ListTile(
              title: const Text('Conexión con el VESC'),
              trailing: SegmentedButton<int>(
                segments: const [ButtonSegment(value: 0, label: Text('UART')), ButtonSegment(value: 1, label: Text('CAN'))],
                selected: {s.link},
                onSelectionChanged: (v) => setState(() => s.link = v.first),
              ),
            ),
            SwitchListTile(
              title: const Text('Bloqueo al encender'),
              value: s.lock,
              onChanged: (v) => setState(() => s.lock = v),
            ),
          ]),
        ),
        _foot('Cambiar la conexión reinicia la pantalla. Con el bloqueo, el patinete no anda hasta desbloquearla con el PIN o con tu móvil.'),
        FilledButton(
          onPressed: s.sameBasics(ble.cfg) || ble.busy ? null : () => ble.save(s),
          child: Text(ble.busy ? 'Guardando…' : 'Guardar en la pantalla'),
        ),
        _head('PIN'),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: pinC,
                  obscureText: true,
                  maxLength: 4,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(labelText: 'PIN nuevo (4 cifras)', counterText: ''),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: 12),
              OutlinedButton(
                onPressed: pinC.text.length != 4 || ble.busy ? null : _changePin,
                child: const Text('Cambiar'),
              ),
            ]),
          ),
        ),
        _foot('Es el mismo PIN para desbloquear la pantalla y para entrar en Ajustes. 0000 quita el PIN y el bloqueo.'),
        for (var i = 0; i < 2; i++) ...[
          _head('Wi-Fi ${i + 1}'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(children: [
                TextField(controller: ssid[i], decoration: const InputDecoration(labelText: 'Nombre de la red'), autocorrect: false),
                TextField(
                  controller: pass[i],
                  obscureText: true,
                  decoration: InputDecoration(
                      labelText: ble.cfg.wifi[i].isEmpty ? 'Contraseña' : 'Contraseña (escríbela otra vez)'),
                ),
                const SizedBox(height: 10),
                Row(children: [
                  OutlinedButton(
                    onPressed: ble.busy
                        ? null
                        : () {
                            ble.saveWifi(i, ssid[i].text.trim(), pass[i].text);
                            pass[i].clear();
                          },
                    child: const Text('Guardar red'),
                  ),
                  const SizedBox(width: 10),
                  if (ble.cfg.wifi[i].isNotEmpty)
                    TextButton(
                      style: TextButton.styleFrom(foregroundColor: red),
                      onPressed: () => ble.saveWifi(i, '', ''),
                      child: const Text('Quitar red'),
                    ),
                ]),
              ]),
            ),
          ),
        ],
        _foot('Para la hora y el tiempo. Solo redes de 2,4 GHz (en el móvil compartiendo internet, activa la banda de 2,4 GHz o «Maximizar compatibilidad»).'),
      ],
    );
  }

  Future<void> _changePin() async {
    final p = pinC.text;
    if (p == '0000') {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('¿Quitar el PIN?'),
          content: const Text('Cualquiera podrá entrar en Ajustes y el patinete dejará de bloquearse.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
            TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Quitar', style: TextStyle(color: red))),
          ],
        ),
      );
      if (ok != true) return;
    }
    ble.changePin(p);
    pinC.clear();
    setState(() {});
  }

  Widget _step(String label, String value, VoidCallback minus, VoidCallback plus) => ListTile(
        title: Text(label),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          IconButton(onPressed: () => setState(minus), icon: const Icon(Icons.remove_circle_outline)),
          SizedBox(width: 64, child: Text(value, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold))),
          IconButton(onPressed: () => setState(plus), icon: const Icon(Icons.add_circle_outline)),
        ]),
      );
}

Widget _head(String t) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 18, 4, 6),
      child: Text(t.toUpperCase(), style: const TextStyle(color: Colors.white54, fontSize: 12, fontWeight: FontWeight.w600)),
    );
Widget _foot(String t) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 6, 4, 10),
      child: Text(t, style: const TextStyle(color: Colors.white54, fontSize: 12)),
    );

// ───────────── Modos ─────────────
class ModesPage extends StatefulWidget {
  const ModesPage({super.key});
  @override
  State<ModesPage> createState() => _ModesPageState();
}

class _ModesPageState extends State<ModesPage> {
  late Settings s = ble.cfg.copy();
  int seen = ble.cfgRev;

  @override
  Widget build(BuildContext context) {
    if (seen != ble.cfgRev) {
      seen = ble.cfgRev;
      s = ble.cfg.copy();
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('Modos', style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold)),
        const SizedBox(height: 10),
        Card(
          child: SwitchListTile(
            title: const Text('Enviar los límites al VESC'),
            value: s.mctl,
            onChanged: (v) => setState(() => s.mctl = v),
          ),
        ),
        _foot('Apagado, el modo solo se muestra. Pon antes en VESC Tool los máximos de tu motor: los modos nunca los superan.'),
        for (var m = 0; m < 3; m++) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
            child: Text(modeNames[m], style: TextStyle(color: modeColors[m], fontWeight: FontWeight.bold, fontSize: 16)),
          ),
          Card(
            child: Column(children: [
              _row('Velocidad máxima', s.lim[m].kmh == 0 ? 'sin límite' : '${s.lim[m].kmh} km/h', () {
                final v = (s.lim[m].kmh == 0 ? 121 : s.lim[m].kmh) - 1;
                s.lim[m].kmh = math.max(5, v);
              }, () {
                final v = (s.lim[m].kmh == 0 ? 121 : s.lim[m].kmh) + 1;
                s.lim[m].kmh = v > 120 ? 0 : v;
              }),
              _row('Batería', '${s.lim[m].batA} A', () => s.lim[m].batA = math.max(1, s.lim[m].batA - 1),
                  () => s.lim[m].batA = math.min(300, s.lim[m].batA + 1)),
              _row('Motor', '${s.lim[m].phA} A', () => s.lim[m].phA = math.max(5, s.lim[m].phA - 5),
                  () => s.lim[m].phA = math.min(500, s.lim[m].phA + 5)),
            ]),
          ),
        ],
        const SizedBox(height: 16),
        FilledButton(
          onPressed: s.sameModes(ble.cfg) || ble.busy ? null : () => ble.saveModes(s),
          child: Text(ble.busy ? 'Guardando…' : 'Guardar modos'),
        ),
        _foot('En vías públicas cumple el límite de tu país. RACE sin límite es solo para circuito o terreno privado.'),
      ],
    );
  }

  Widget _row(String label, String value, VoidCallback minus, VoidCallback plus) => ListTile(
        title: Text(label),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          IconButton(onPressed: () => setState(minus), icon: const Icon(Icons.remove_circle_outline)),
          SizedBox(width: 84, child: Text(value, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold))),
          IconButton(onPressed: () => setState(plus), icon: const Icon(Icons.add_circle_outline)),
        ]),
      );
}

// ───────────── Historial ─────────────
class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key});
  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  @override
  void initState() {
    super.initState();
    ble.loadHistory();
  }

  @override
  Widget build(BuildContext context) {
    final st = ble.stats;
    const names = ['0-30 km/h', '0-50 km/h', '0-100 km/h', '100 m'];
    return RefreshIndicator(
      onRefresh: () async => ble.loadHistory(),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Historial', style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold)),
          _head('Récords'),
          Card(
            child: Column(children: [
              for (var k = 0; k < 4; k++) _kv(names[k], st.perf[k] > 0 ? '${st.perf[k].toStringAsFixed(2)} s' : '—'),
              _kv('Velocidad máxima', st.top > 0 ? '${Fmt.one(st.top)} km/h' : '—'),
            ]),
          ),
          _head('Por modo'),
          Card(
            child: Column(children: [
              for (var m = 0; m < 3; m++)
                ListTile(
                  dense: true,
                  title: Text(modeNames[m], style: TextStyle(color: modeColors[m], fontWeight: FontWeight.bold)),
                  trailing: Text('${Fmt.one(st.modeKm[m])} km · ${Fmt.duration(st.modeSec[m])}',
                      style: const TextStyle(color: Colors.white70)),
                ),
            ]),
          ),
          _head('Viajes'),
          Card(
            child: Column(children: [
              if (ble.rides.isEmpty) const ListTile(title: Text('Todavía no hay viajes.', style: TextStyle(color: Colors.white54))),
              for (final r in ble.rides)
                ListTile(
                  title: Text(Fmt.date(r.epoch, localAsUtc: true), style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text(_detail(r)),
                  trailing: Text('${r.km.toStringAsFixed(2)} km', style: const TextStyle(color: teal, fontWeight: FontWeight.bold)),
                ),
              if (ble.rides.isNotEmpty) _clear('Borrar viajes', 'rides', '¿Borrar todos los viajes?', 'También se borran los km por modo.'),
            ]),
          ),
          _head('Fallos del VESC'),
          Card(
            child: Column(children: [
              if (ble.faults.isEmpty) const ListTile(title: Text('Sin fallos.', style: TextStyle(color: Colors.white54))),
              for (final f in ble.faults)
                ListTile(
                  title: Text(f.count > 1 ? '${f.name}  ×${f.count}' : f.name,
                      style: const TextStyle(color: red, fontWeight: FontWeight.bold)),
                  subtitle: Text('${Fmt.date(f.epoch, localAsUtc: false)} · ${Fmt.one(f.odo)} km · VESC ${f.vesc}'),
                ),
              if (ble.faults.isNotEmpty) _clear('Borrar fallos', 'faults', '¿Borrar el registro de fallos?', 'No se puede deshacer.'),
            ]),
          ),
        ],
      ),
    );
  }

  Widget _kv(String k, String v) => ListTile(dense: true, title: Text(k), trailing: Text(v, style: const TextStyle(color: Colors.white70)));

  String _detail(Ride r) {
    var s = '${Fmt.duration(r.secs)} · máx ${Fmt.one(r.vmax)} km/h';
    if (r.km > 0.05) s += ' · ${(r.wh / r.km).round()} Wh/km';
    if (r.bestLap > 0) s += ' · vuelta ${Fmt.one(r.bestLap)} s';
    return s;
  }

  Widget _clear(String label, String what, String title, String msg) => TextButton(
        style: TextButton.styleFrom(foregroundColor: red),
        onPressed: () async {
          final ok = await showDialog<bool>(
            context: context,
            builder: (c) => AlertDialog(
              title: Text(title),
              content: Text(msg),
              actions: [
                TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
                TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Borrar', style: TextStyle(color: red))),
              ],
            ),
          );
          if (ok == true) ble.clear(what);
        },
        child: Text(label),
      );
}

// ───────────── Actualizaciones (app y pantalla) ─────────────
class UpdatesCard extends StatelessWidget {
  const UpdatesCard({super.key});
  @override
  Widget build(BuildContext context) {
    final fw = updates.displayUpdate(ble.board, ble.cfg.ver);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _head('Actualizaciones'),
      Card(
        child: Column(children: [
          ListTile(
            leading: const Icon(Icons.phone_android),
            title: const Text('App'),
            subtitle: Text(updates.appUpdate ? 'Hay una versión nueva' : 'Al día${updates.appVersion.isEmpty ? '' : ' (${updates.appVersion}+${updates.appBuild})'}'),
            trailing: updates.appUpdate
                ? FilledButton(onPressed: updates.openAppDownload, child: const Text('Actualizar'))
                : null,
          ),
          ListTile(
            leading: const Icon(Icons.developer_board),
            title: const Text('Pantalla'),
            subtitle: Text(fw != null
                ? 'v${ble.cfg.ver} → v${fw.ver} disponible'
                : 'v${ble.cfg.ver}${updates.checked ? ' · al día' : ''}'),
            trailing: fw != null
                ? FilledButton(onPressed: ble.updating ? null : () => _updateDisplay(context, fw), child: const Text('Actualizar'))
                : IconButton(icon: const Icon(Icons.refresh), onPressed: updates.check),
          ),
        ]),
      ),
      if (fw != null && !ble.canUpdateDisplay)
        _foot('Esta pantalla todavía no se puede actualizar por Bluetooth: súbele una vez el firmware por USB.'),
    ]);
  }

  Future<void> _updateDisplay(BuildContext context, FwInfo fw) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Actualizar la pantalla a v${fw.ver}'),
        content: const Text('Con el patinete parado y el móvil cerca. Tarda 1-3 minutos y al acabar la pantalla se reinicia.\n\n'
            'Si se corta, la pantalla sigue con la versión que tiene ahora.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Actualizar')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final progress = ValueNotifier<double?>(null);
    final status = ValueNotifier('Descargando…');
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (c) => PopScope(
        canPop: false,
        child: AlertDialog(
          title: const Text('Actualizando la pantalla'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            ValueListenableBuilder(valueListenable: status, builder: (_, s, __) => Text(s)),
            const SizedBox(height: 16),
            ValueListenableBuilder(
                valueListenable: progress,
                builder: (_, p, __) => Column(children: [
                      LinearProgressIndicator(value: p),
                      if (p != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text('${(p * 100).round()} %')),
                    ])),
          ]),
        ),
      ),
    );
    String? err;
    try {
      final bin = await updates.download(fw);
      if (bin == null) {
        err = 'No se pudo descargar la actualización. Revisa la conexión a internet.';
      } else {
        status.value = 'Enviando a la pantalla… No cierres la app.';
        progress.value = 0;
        err = await ble.updateDisplay(bin, fw.md5, (p) => progress.value = p);
      }
    } catch (_) {
      err = 'No se pudo descargar la actualización. Revisa la conexión a internet.';
    }
    if (!context.mounted) return;
    Navigator.of(context, rootNavigator: true).pop();
    showDialog(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(err == null ? 'Pantalla actualizada' : 'No se pudo actualizar'),
        content: Text(err ?? 'La pantalla se está reiniciando con la v${fw.ver}. La app se reconecta sola.'),
        actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Vale'))],
      ),
    );
  }
}

// ───────────── Contactos favoritos (se ven en la pantalla) ─────────────
class FavoritesCard extends StatelessWidget {
  const FavoritesCard({super.key});
  @override
  Widget build(BuildContext context) {
    final l = favorites.list;
    void say(String? m) {
      if (m != null) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _head('Contactos en la pantalla'),
      Card(
        child: Column(children: [
          if (l.isEmpty)
            const ListTile(title: Text('Sin favoritos', style: TextStyle(color: Colors.white54))),
          for (var i = 0; i < l.length; i++)
            ListTile(
              dense: true,
              leading: const Icon(Icons.star, color: orange),
              title: Text(l[i].name),
              subtitle: Text(l[i].number, style: const TextStyle(color: Colors.white54)),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                if (i > 0)
                  IconButton(icon: const Icon(Icons.arrow_upward), onPressed: () => favorites.move(i, i - 1)),
                IconButton(icon: const Icon(Icons.delete_outline, color: red), onPressed: () => favorites.remove(i)),
              ]),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
            child: Wrap(spacing: 10, runSpacing: 6, children: [
              OutlinedButton.icon(
                onPressed: l.length >= favMax ? null : () async => say(await favorites.pick()),
                icon: const Icon(Icons.person_add),
                label: const Text('Añadir'),
              ),
              if (Platform.isAndroid)
                OutlinedButton.icon(
                  onPressed: l.length >= favMax ? null : () async => say(await favorites.importStarred()),
                  icon: const Icon(Icons.star_outline),
                  label: const Text('Traer los de estrella'),
                ),
            ]),
          ),
        ]),
      ),
      _foot('Hasta $favMax. En la pantalla sale la página CONTACTS: toca un nombre y vuelve a tocarlo para llamar. '
          'A la pantalla solo van los nombres; los números se quedan en el móvil.'),
    ]);
  }
}

// ───────────── Imagen de arranque de la pantalla ─────────────
class BootImageCard extends StatelessWidget {
  const BootImageCard({super.key});

  /// Recorta al centro a 3:2, la deja en 480x320 y la pasa a RGB565 (big-endian)
  static Uint8List toRgb565(Uint8List file) {
    var im = img.decodeImage(file)!;
    im = img.bakeOrientation(im);
    const w = 480, h = 320;
    if (im.width * h > im.height * w) {
      final nw = im.height * w ~/ h;
      im = img.copyCrop(im, x: (im.width - nw) ~/ 2, y: 0, width: nw, height: im.height);
    } else {
      final nh = im.width * h ~/ w;
      im = img.copyCrop(im, x: 0, y: (im.height - nh) ~/ 2, width: im.width, height: nh);
    }
    im = img.copyResize(im, width: w, height: h, interpolation: img.Interpolation.average);
    final out = Uint8List(w * h * 2);
    var i = 0;
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final p = im.getPixel(x, y);
        final v = ((p.r.toInt() & 0xF8) << 8) | ((p.g.toInt() & 0xFC) << 3) | (p.b.toInt() >> 3);
        out[i++] = v >> 8;
        out[i++] = v & 0xFF;
      }
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    void say(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _head('Imagen al encender'),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Wrap(spacing: 10, runSpacing: 6, children: [
            FilledButton.icon(
              onPressed: ble.updating ? null : () => _change(context),
              icon: const Icon(Icons.image),
              label: const Text('Cambiar imagen'),
            ),
            OutlinedButton(
              onPressed: ble.updating
                  ? null
                  : () async => say(await ble.resetBootImage() ? 'Vuelve la imagen por defecto' : 'No se pudo'),
              child: const Text('Por defecto'),
            ),
          ]),
        ),
      ),
      _foot('Se recorta al centro en horizontal (480 × 320). Se ve al encender la próxima vez.'),
    ]);
  }

  Future<void> _change(BuildContext context) async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (x == null || !context.mounted) return;
    final progress = ValueNotifier<double?>(null);
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (c) => PopScope(
        canPop: false,
        child: AlertDialog(
          title: const Text('Enviando la imagen'),
          content: ValueListenableBuilder(
              valueListenable: progress,
              builder: (_, p, __) => Column(mainAxisSize: MainAxisSize.min, children: [
                    LinearProgressIndicator(value: p),
                    if (p != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text('${(p * 100).round()} %')),
                  ])),
        ),
      ),
    );
    String? err;
    try {
      final data = toRgb565(await x.readAsBytes());
      progress.value = 0;
      err = await ble.sendBootImage(data, (p) => progress.value = p);
    } catch (_) {
      err = 'No se pudo leer la imagen.';
    }
    if (!context.mounted) return;
    Navigator.of(context, rootNavigator: true).pop();
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(err ?? 'Imagen guardada. Se verá la próxima vez que enciendas.')));
  }
}
