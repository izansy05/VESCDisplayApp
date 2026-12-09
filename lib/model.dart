// Datos que manda la pantalla (ver VESC_Display_App.ino, apartado "APP DEL IPHONE")
import 'package:intl/intl.dart';

typedef Json = Map<String, dynamic>;

num _n(dynamic v, [num d = 0]) => v is num ? v : d;
int _i(dynamic v, [int d = 0]) => v is num ? v.toInt() : (v is bool ? (v ? 1 : 0) : d);
double _d(dynamic v, [double d = 0]) => v is num ? v.toDouble() : d;
bool _b(dynamic v, [bool d = false]) => v is bool ? v : (v is num ? v != 0 : d);

const modeNames = ['ECO', 'NORMAL', 'RACE'];

/// Limites de un modo (kmh 0 = sin limite)
class ModeLim {
  int kmh, batA, phA;
  ModeLim(this.kmh, this.batA, this.phA);
  ModeLim copy() => ModeLim(kmh, batA, phA);
  List<int> toJson() => [kmh, batA, phA];
  @override
  bool operator ==(Object other) => other is ModeLim && other.kmh == kmh && other.batA == batA && other.phA == phA;
  @override
  int get hashCode => Object.hash(kmh, batA, phA);
}

/// Ajustes de la pantalla (respuesta a "get")
class Settings {
  String ver = '';
  int poles = 15;
  double wheel = 10;
  int series = 13;
  int cap = 20;
  int link = 0; // 0 UART, 1 CAN
  bool lock = true;
  bool mctl = false;
  int mode = 1;
  bool pin = true;
  List<ModeLim> lim = [ModeLim(25, 15, 30), ModeLim(40, 30, 60), ModeLim(0, 50, 100)];
  List<String> wifi = ['', ''];

  Settings();

  Settings.fromJson(Json d) {
    ver = d['ver'] is String ? d['ver'] : '';
    poles = _i(d['poles'], poles);
    wheel = _d(d['wheel'], wheel);
    series = _i(d['series'], series);
    cap = _i(d['cap'], cap);
    link = _i(d['link'], link);
    lock = _b(d['lock'], lock);
    mctl = _b(d['mctl'], mctl);
    mode = _i(d['mode'], mode);
    pin = _b(d['pin'], pin);
    final l = d['lim'];
    if (l is List && l.length == 3) {
      lim = l.map((m) => ModeLim(_i(m[0]), _i(m[1]), _i(m[2]))).toList();
    }
    final w = d['wifi'];
    if (w is List && w.length == 2) wifi = w.map((e) => '$e').toList();
  }

  Settings copy() => Settings()
    ..ver = ver
    ..poles = poles
    ..wheel = wheel
    ..series = series
    ..cap = cap
    ..link = link
    ..lock = lock
    ..mctl = mctl
    ..mode = mode
    ..pin = pin
    ..lim = lim.map((e) => e.copy()).toList()
    ..wifi = List.of(wifi);

  bool sameBasics(Settings o) =>
      poles == o.poles && wheel == o.wheel && series == o.series && cap == o.cap && link == o.link && lock == o.lock;
  bool sameModes(Settings o) => mctl == o.mctl && List.generate(3, (i) => lim[i] == o.lim[i]).every((e) => e);
}

/// Datos en vivo (cada 250 ms)
class Live {
  bool online = false, locked = false, wifi = false;
  double speed = 0, volts = 0, range = 0, kw = 0, trip = 0, odo = 0, whkm = 0;
  int pct = 0, tMotor = 0, tFet = 0, duty = 0, mode = 1, vescs = 0, fault = 0;

  Live();
  Live.fromJson(Json d) {
    online = _b(d['on']);
    speed = _d(d['spd']);
    pct = _i(d['pct']);
    volts = _d(d['v']);
    range = _d(d['rng']);
    tMotor = _i(d['tm']);
    tFet = _i(d['tf']);
    kw = _d(d['kw']);
    duty = _i(d['duty']);
    trip = _d(d['trip']);
    odo = _d(d['odo']);
    whkm = _d(d['whkm']);
    mode = _i(d['mode'], 1);
    vescs = _i(d['n']);
    locked = _b(d['lockd']);
    wifi = _b(d['wifi']);
    fault = _i(d['fault']);
  }
}

class Ride {
  final int epoch; // hora local guardada como si fuera UTC (0 = sin hora)
  final int secs;
  final double km, wh, vmax, bestLap;
  Ride(List a)
      : epoch = _i(a[0]),
        secs = _i(a[1]),
        km = _d(a[2]),
        wh = _d(a[3]),
        vmax = _d(a[4]),
        bestLap = a.length > 5 ? _d(a[5]) : 0;
}

class Fault {
  final int epoch; // hora UTC real (0 = sin hora)
  final double odo;
  final int code, vesc, count;
  final String name;
  Fault(List a)
      : epoch = _i(a[0]),
        odo = _d(a[1]),
        code = _i(a[2]),
        vesc = _i(a[3]),
        count = _i(a[4]),
        name = a.length > 5 ? '${a[5]}' : '';
}

/// Km y tiempo por modo, records de aceleracion y velocidad maxima
class Stats {
  List<double> modeKm = [0, 0, 0];
  List<int> modeSec = [0, 0, 0];
  List<double> perf = [0, 0, 0, 0]; // 0-30, 0-50, 0-100 km/h, 100 m (s)
  double top = 0;
}

class Fmt {
  static String duration(int s) {
    final h = s ~/ 3600, m = (s % 3600) ~/ 60;
    return h > 0 ? '$h h $m min' : '$m min';
  }

  static String date(int epoch, {required bool localAsUtc}) {
    if (epoch <= 0) return 'Sin hora';
    final t = DateTime.fromMillisecondsSinceEpoch(epoch * 1000, isUtc: localAsUtc);
    return DateFormat('d MMM yyyy, HH:mm', 'es_ES').format(localAsUtc ? t : t.toLocal());
  }

  static String one(num v) => v.toStringAsFixed(1);
}

num numOf(dynamic v) => _n(v);
