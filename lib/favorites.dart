// Contactos favoritos para la pantalla: los nombres van a la pantalla, los numeros se quedan en el movil
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_contacts/flutter_contacts.dart' as fc;
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

const favMax = 8;

class Fav {
  final String name, number;
  Fav(this.name, this.number);
  Map<String, String> toJson() => {'n': name, 't': number};
}

class Favorites extends ChangeNotifier {
  List<Fav> list = [];
  static const _call = MethodChannel('vesc/call');

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    try {
      final l = jsonDecode(p.getString('favs') ?? '[]') as List;
      list = l.map((e) => Fav('${e['n']}', '${e['t']}')).toList();
    } catch (_) {
      list = [];
    }
    notifyListeners();
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('favs', jsonEncode(list.map((e) => e.toJson()).toList()));
    notifyListeners();
  }

  List<String> get names => list.map((e) => e.name).toList();

  /// Elegir un contacto con el selector del movil
  Future<String?> pick() async {
    if (list.length >= favMax) return 'Como máximo $favMax favoritos.';
    final c = await fc.FlutterContacts.native
        .showPicker(properties: {fc.ContactProperty.name, fc.ContactProperty.phone});
    if (c == null) return null;
    final name = c.displayName ?? '';
    if (c.phones.isEmpty) return '$name no tiene número.';
    list.add(Fav(name, c.phones.first.number));
    await _save();
    return null;
  }

  /// Android: traer los contactos marcados con estrella en el movil
  Future<String> importStarred() async {
    final st = await fc.FlutterContacts.permissions.request(fc.PermissionType.read);
    if (st != fc.PermissionStatus.granted && st != fc.PermissionStatus.limited) return 'Falta el permiso de contactos.';
    final all = await fc.FlutterContacts.getAll(
        properties: {fc.ContactProperty.name, fc.ContactProperty.phone, fc.ContactProperty.favorite});
    var added = 0;
    for (final c in all.where((c) => c.android?.isFavorite == true && c.phones.isNotEmpty)) {
      if (list.length >= favMax) break;
      final name = c.displayName ?? '';
      if (list.any((f) => f.name == name)) continue;
      list.add(Fav(name, c.phones.first.number));
      added++;
    }
    await _save();
    return added == 0 ? 'No hay más contactos con estrella en el móvil.' : 'Añadidos $added favoritos.';
  }

  Future<void> remove(int i) async {
    list.removeAt(i);
    await _save();
  }

  Future<void> move(int from, int to) async {
    final f = list.removeAt(from);
    list.insert(to > from ? to - 1 : to, f);
    await _save();
  }

  /// La pantalla pidio llamar al favorito i
  Future<String?> call(int i) async {
    if (i < 0 || i >= list.length) return null;
    final f = list[i];
    if (Platform.isAndroid) {
      if (!await Permission.phone.request().isGranted) return 'Falta el permiso de llamadas.';
      final r = await _call.invokeMethod<String>('call', {'number': f.number});
      return r == 'ok' ? 'Llamando a ${f.name}' : 'No se pudo llamar a ${f.name}';
    }
    // iPhone: Apple pide confirmar la llamada en el movil
    await launchUrl(Uri(scheme: 'tel', path: f.number));
    return 'Confirma la llamada a ${f.name} en el iPhone';
  }
}
