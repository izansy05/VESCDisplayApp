// Conexion con la pantalla por Bluetooth (servicio CFG del firmware VESC_Display_App)
import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'model.dart';

final nusService = Guid('6e400001-b5a3-f393-e0a9-e50e24dcca9e');
final cfgService = Guid('7d2e0001-6f3a-4c1e-9b8a-56a1d3c0e001');
final cfgRx = Guid('7d2e0002-6f3a-4c1e-9b8a-56a1d3c0e001');
final cfgTx = Guid('7d2e0003-6f3a-4c1e-9b8a-56a1d3c0e001');
final cfgOta = Guid('7d2e0004-6f3a-4c1e-9b8a-56a1d3c0e001');

enum Phase { bluetoothOff, noPermission, searching, connecting, oldFirmware, needPin, ready }

class Ble extends ChangeNotifier {
  Phase phase = Phase.searching;
  Settings cfg = Settings();
  int cfgRev = 0;
  Live? live;
  List<Ride> rides = [];
  List<Fault> faults = [];
  Stats stats = Stats();
  String? pinError;
  bool busy = false;

  BluetoothDevice? _dev;
  BluetoothCharacteristic? _rx, _ota;
  String board = '';
  bool updating = false;
  // Favoritos: nombres para la pantalla y llamada cuando la pantalla lo pide
  List<String> Function()? favNames;
  Future<String?> Function(int)? onCall;
  final _waiters = <String, Completer<Json>>{};
  StreamSubscription? _notifySub, _connSub, _scanSub;
  final _buf = StringBuffer();
  String? _notice;
  bool _wantLive = false, _starting = false;
  String _pin = '';

  String? takeNotice() {
    final n = _notice;
    _notice = null;
    return n;
  }

  void _set(Phase p) {
    phase = p;
    notifyListeners();
  }

  void _say(String s) {
    _notice = s;
    notifyListeners();
  }

  // ───── Arranque: permisos, Bluetooth encendido y busqueda ─────
  Future<void> start() async {
    if (_starting) return;
    _starting = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      _pin = prefs.getString('pin') ?? '';
      if (Platform.isAndroid) {
        final r = await [Permission.bluetoothScan, Permission.bluetoothConnect, Permission.locationWhenInUse].request();
        r.remove(Permission.locationWhenInUse); // solo hace falta en Android 11 o anterior
        if (r.values.any((s) => !s.isGranted)) {
          _set(Phase.noPermission);
          return;
        }
      }
      FlutterBluePlus.adapterState.listen((s) {
        if (s == BluetoothAdapterState.off) {
          _drop();
          _set(Phase.bluetoothOff);
        } else if (s == BluetoothAdapterState.on && phase == Phase.bluetoothOff) {
          _search();
        }
      });
      if (await FlutterBluePlus.adapterState.first == BluetoothAdapterState.on) _search();
    } finally {
      _starting = false;
    }
  }

  void retry() {
    if (phase == Phase.noPermission) {
      start();
      return;
    }
    _drop();
    _search();
  }

  Future<void> _search() async {
    if (FlutterBluePlus.adapterStateNow != BluetoothAdapterState.on) {
      _set(Phase.bluetoothOff);
      return;
    }
    _set(Phase.searching);
    // Ya emparejada o conectada (p. ej. por el sistema): directo
    for (final d in [...FlutterBluePlus.connectedDevices, ...await _bonded()]) {
      if (_isDisplay(d.platformName)) {
        _connect(d);
        return;
      }
    }
    await _scanSub?.cancel();
    _scanSub = FlutterBluePlus.onScanResults.listen((rs) {
      for (final r in rs) {
        final name = r.advertisementData.advName.isNotEmpty ? r.advertisementData.advName : r.device.platformName;
        if (_isDisplay(name) || r.advertisementData.serviceUuids.contains(nusService)) {
          FlutterBluePlus.stopScan();
          _scanSub?.cancel();
          _connect(r.device);
          return;
        }
      }
    });
    try {
      await FlutterBluePlus.startScan(timeout: const Duration(seconds: 30));
    } catch (_) {}
  }

  Future<List<BluetoothDevice>> _bonded() async {
    if (!Platform.isAndroid) return [];
    try {
      return await FlutterBluePlus.bondedDevices;
    } catch (_) {
      return [];
    }
  }

  bool _isDisplay(String n) => n.startsWith('VESC Disp');

  Future<void> _connect(BluetoothDevice d) async {
    _dev = d;
    _set(Phase.connecting);
    await _connSub?.cancel();
    var wasConnected = false;   // el primer aviso es el estado actual (desconectado): no cuenta
    _connSub = d.connectionState.listen((s) {
      if (s == BluetoothConnectionState.connected) wasConnected = true;
      if (s == BluetoothConnectionState.disconnected && wasConnected && _dev == d && phase != Phase.searching) {
        _drop();
        _say('Pantalla desconectada');
        Future.delayed(const Duration(seconds: 2), _search);
      }
    });
    try {
      await d.connect(timeout: const Duration(seconds: 15), autoConnect: false, license: License.nonprofit);
      if (Platform.isAndroid) {
        // La caracteristica de ajustes pide enlace cifrado. La pantalla pide emparejar
        // ella sola al conectar: se espera a que termine y solo se pide si no empieza.
        if (await d.bondState.first != BluetoothBondState.bonded) {
          try {
            final st = await d.bondState
                .firstWhere((b) => b != BluetoothBondState.none)
                .timeout(const Duration(seconds: 3));
            if (st == BluetoothBondState.bonding) {
              await d.bondState
                  .firstWhere((b) => b != BluetoothBondState.bonding)
                  .timeout(const Duration(seconds: 30));
            }
          } on TimeoutException {
            try {
              await d.createBond(timeout: 30);
            } catch (_) {}
          } catch (_) {}
        }
      }
      final svcs = await d.discoverServices();
      final svc = svcs.where((s) => s.uuid == cfgService).firstOrNull;
      if (svc == null) {
        _set(Phase.oldFirmware);
        return;
      }
      _rx = svc.characteristics.firstWhere((c) => c.uuid == cfgRx);
      _ota = svc.characteristics.where((c) => c.uuid == cfgOta).firstOrNull;
      final tx = svc.characteristics.firstWhere((c) => c.uuid == cfgTx);
      await _notifySub?.cancel();
      _notifySub = tx.onValueReceived.listen(_onBytes);
      d.cancelWhenDisconnected(_notifySub!);
      await tx.setNotifyValue(true);
      await _send({'c': 'hello'});
    } catch (e) {
      debugPrint('connect: $e');
      _drop();
      _say('No se pudo conectar. Reintentando…');
      Future.delayed(const Duration(seconds: 3), _search);
    }
  }

  void _drop() {
    for (final w in _waiters.values) {
      if (!w.isCompleted) w.completeError('desconectada');
    }
    _waiters.clear();
    _ota = null;
    _notifySub?.cancel();
    _notifySub = null;
    _rx = null;
    final d = _dev;
    _dev = null;
    d?.disconnect();
    live = null;
    busy = false;
  }

  // ───── Envio y recepcion de lineas JSON ─────
  Future<void> _send(Json m) async {
    final rx = _rx;
    if (rx == null) return;
    final bytes = utf8.encode('${jsonEncode(m)}\n');
    final d = _dev;
    final chunk = (d == null ? 20 : d.mtuNow - 3).clamp(20, 244);
    try {
      for (var i = 0; i < bytes.length; i += chunk) {
        await rx.write(bytes.sublist(i, (i + chunk).clamp(0, bytes.length)), withoutResponse: false);
      }
    } catch (e) {
      debugPrint('send: $e');
    }
  }

  void _onBytes(List<int> v) {
    _buf.write(utf8.decode(v, allowMalformed: true));
    var s = _buf.toString();
    int nl;
    while ((nl = s.indexOf('\n')) >= 0) {
      final line = s.substring(0, nl);
      s = s.substring(nl + 1);
      try {
        final m = jsonDecode(line);
        if (m is Map<String, dynamic>) _handle(m);
      } catch (_) {}
    }
    _buf
      ..clear()
      ..write(s);
  }

  void _handle(Json m) {
    final w = _waiters.remove(m['c']);
    if (w != null && !w.isCompleted) w.complete(m);
    if (m['err'] == 'auth') {
      _set(Phase.needPin);
      return;
    }
    switch (m['c']) {
      case 'hello':
        cfg.ver = '${m['ver'] ?? ''}';
        board = '${m['board'] ?? ''}';
        if (m['auth'] == true) {
          _ready();
        } else if (_pin.isNotEmpty) {
          _send({'c': 'auth', 'pin': _pin});
        } else {
          _set(Phase.needPin);
        }
      case 'auth':
        if (m['ok'] == true) {
          pinError = null;
          SharedPreferences.getInstance().then((p) => p.setString('pin', _pin));
          _ready();
        } else {
          _pin = '';
          SharedPreferences.getInstance().then((p) => p.remove('pin'));
          pinError = m['wait'] != null ? 'Demasiados intentos. Espera ${m['wait']} s.' : 'PIN incorrecto';
          _set(Phase.needPin);
        }
      case 'get':
        _setCfg(m);
      case 'set':
        busy = false;
        _setCfg(m);
        _say(m['restart'] == true ? 'Guardado. La pantalla se reinicia…' : 'Guardado en la pantalla');
      case 'pin':
        busy = false;
        if (m['ok'] == true) {
          cfg.pin = m['pin'] == true;
          _say(cfg.pin ? 'PIN cambiado' : 'PIN quitado');
        } else {
          _say('PIN no válido');
        }
      case 'wifi':
        busy = false;
        if (m['ok'] == true) {
          _setCfg(m);
          _say(m['restart'] == true ? 'Red guardada. La pantalla se reiniciará cuando esté parada.' : 'Red guardada');
        } else {
          _say('Revisa la red: la contraseña necesita 8 caracteres o más');
        }
      case 'live':
        if (m.containsKey('spd')) {
          live = Live.fromJson(m);
          notifyListeners();
        }
      case 'rides':
        final r = m['r'];
        rides = r is List ? r.whereType<List>().map(Ride.new).toList() : [];
        final st = Stats();
        final mk = m['mk'], ms = m['ms'], pf = m['perf'];
        if (mk is List) st.modeKm = List.generate(3, (i) => i < mk.length ? numOf(mk[i]).toDouble() : 0);
        if (ms is List) st.modeSec = List.generate(3, (i) => i < ms.length ? numOf(ms[i]).toInt() : 0);
        if (pf is List) st.perf = List.generate(4, (i) => i < pf.length ? numOf(pf[i]).toDouble() : 0);
        st.top = numOf(m['top']).toDouble();
        stats = st;
        notifyListeners();
      case 'faults':
        final f = m['f'];
        faults = f is List ? f.whereType<List>().map(Fault.new).toList() : [];
        notifyListeners();
      case 'call':
        final i = m['i'];
        if (i is num && onCall != null) onCall!(i.toInt()).then((r) { if (r != null) _say(r); });
      case 'clear':
        loadHistory();
    }
  }

  void _setCfg(Json m) {
    final keepVer = cfg.ver;
    cfg = Settings.fromJson(m);
    if (cfg.ver.isEmpty) cfg.ver = keepVer;
    cfgRev++;
    notifyListeners();
  }

  void _ready() {
    _set(Phase.ready);
    _send({'c': 'get'});
    if (_wantLive) _send({'c': 'live', 'on': true});
    sendFavs();
  }

  void sendFavs() {
    if (phase != Phase.ready || favNames == null) return;
    _send({'c': 'favs', 'n': favNames!()});
  }

  // ───── Acciones de la interfaz ─────
  void unlock(String pin) {
    _pin = pin;
    pinError = null;
    _send({'c': 'auth', 'pin': pin});
  }

  void setLive(bool on) {
    _wantLive = on;
    if (phase == Phase.ready) _send({'c': 'live', 'on': on});
  }

  void setMode(int m) {
    _send({'c': 'set', 'mode': m});
  }

  void save(Settings s) {
    busy = true;
    notifyListeners();
    _send({'c': 'set', 'poles': s.poles, 'wheel': s.wheel, 'series': s.series, 'cap': s.cap, 'link': s.link, 'lock': s.lock});
  }

  void saveModes(Settings s) {
    busy = true;
    notifyListeners();
    _send({'c': 'set', 'mctl': s.mctl, 'lim': s.lim.map((e) => e.toJson()).toList()});
  }

  void changePin(String p) {
    busy = true;
    notifyListeners();
    _pin = p;
    SharedPreferences.getInstance().then((x) => x.setString('pin', p));
    _send({'c': 'pin', 'new': p});
  }

  void saveWifi(int i, String ssid, String pass) {
    busy = true;
    notifyListeners();
    _send({'c': 'wifi', 'i': i, 'ssid': ssid, 'pass': pass});
  }

  void loadHistory() {
    _send({'c': 'rides'});
    _send({'c': 'faults'});
  }

  void clear(String what) => _send({'c': 'clear', 'what': what});

  // ───── Imagen de arranque ─────
  /// Manda una imagen 480x320 en RGB565 (big-endian). Devuelve null si fue bien.
  Future<String?> sendBootImage(Uint8List rgb565, void Function(double) progress) async {
    final ota = _ota;
    if (ota == null) return 'Esta pantalla necesita el firmware 1.6 o más nuevo.';
    updating = true;
    notifyListeners();
    final hadLive = _wantLive;
    try {
      if (hadLive) _send({'c': 'live', 'on': false});
      final r = await _ask({'c': 'img_begin', 'size': rgb565.length});
      if (r['ok'] != true) return 'La pantalla no aceptó la imagen (${r['err']}). Actualiza la pantalla.';
      final chunk = ((_dev?.mtuNow ?? 23) - 3).clamp(20, 512);
      for (var i = 0; i < rgb565.length; i += chunk) {
        if (_ota == null) return 'Se perdió la conexión.';
        await ota.write(rgb565.sublist(i, (i + chunk).clamp(0, rgb565.length)), withoutResponse: false, timeout: 15);
        progress((i + chunk).clamp(0, rgb565.length) / rgb565.length);
      }
      final e = await _ask({'c': 'img_end'}, timeout: const Duration(seconds: 15));
      return e['ok'] == true ? null : 'La imagen llegó mal. Prueba otra vez.';
    } catch (_) {
      return 'Se cortó el envío. Prueba otra vez.';
    } finally {
      updating = false;
      if (hadLive && phase == Phase.ready) _send({'c': 'live', 'on': true});
      notifyListeners();
    }
  }

  Future<bool> resetBootImage() async {
    try {
      final r = await _ask({'c': 'img_reset'});
      return r['ok'] == true;
    } catch (_) {
      return false;
    }
  }

  // ───── Actualizar la pantalla ─────
  bool get canUpdateDisplay => _ota != null && board.isNotEmpty;

  Future<Json> _ask(Json m, {Duration timeout = const Duration(seconds: 10)}) {
    final c = Completer<Json>();
    _waiters[m['c'] as String] = c;
    _send(m);
    return c.future.timeout(timeout);
  }

  /// Manda el firmware por Bluetooth. Devuelve null si fue bien o el motivo del fallo.
  Future<String?> updateDisplay(Uint8List bin, String md5, void Function(double) progress) async {
    final ota = _ota;
    if (ota == null) return 'Esta pantalla no admite actualizar por Bluetooth. Súbele una vez el firmware por USB.';
    updating = true;
    notifyListeners();
    final hadLive = _wantLive;
    try {
      if (hadLive) _send({'c': 'live', 'on': false});
      final r = await _ask({'c': 'ota', 'board': board, 'size': bin.length, 'md5': md5});
      if (r['ok'] != true) {
        return switch (r['err']) {
          'moving' => 'Para el patinete antes de actualizar.',
          'board' => 'Este firmware no es para esta pantalla.',
          'space' => 'La pantalla no tiene sitio para la actualización. Súbele una vez el firmware por USB.',
          _ => 'La pantalla no aceptó la actualización (${r['err']}).',
        };
      }
      final chunk = ((_dev?.mtuNow ?? 23) - 3).clamp(20, 512);
      for (var i = 0; i < bin.length; i += chunk) {
        if (_ota == null) return 'Se perdió la conexión. La pantalla sigue con la versión anterior.';
        await ota.write(bin.sublist(i, (i + chunk).clamp(0, bin.length)), withoutResponse: false, timeout: 15);
        progress((i + chunk).clamp(0, bin.length) / bin.length);
      }
      final e = await _ask({'c': 'ota_end'}, timeout: const Duration(seconds: 30));
      if (e['ok'] != true) return 'El archivo llegó mal (${e['err']}). La pantalla sigue con la versión anterior.';
      return null;
    } catch (e) {
      try {
        _send({'c': 'ota_abort'});
      } catch (_) {}
      return 'Se cortó la actualización. La pantalla sigue con la versión anterior.';
    } finally {
      updating = false;
      if (hadLive && phase == Phase.ready) _send({'c': 'live', 'on': true});
      notifyListeners();
    }
  }
}
