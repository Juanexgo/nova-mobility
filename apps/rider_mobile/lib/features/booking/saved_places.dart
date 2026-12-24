import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'booking_api.dart';

abstract interface class PlaceMemory {
  Future<List<BookingPlace>> recent();
  Future<Map<String, BookingPlace>> favorites();
  Future<void> remember(BookingPlace place);
  Future<void> favorite(String label, BookingPlace place);
}

class SavedPlaces implements PlaceMemory {
  SavedPlaces(this.sessionId);
  final String sessionId;
  String get _prefix =>
      'nova.places.${base64Url.encode(utf8.encode(sessionId))}';
  @override
  Future<List<BookingPlace>> recent() async {
    try {
      final p = await SharedPreferences.getInstance();
      return ((jsonDecode(p.getString('$_prefix.recent') ?? '[]')) as List)
          .map((j) => BookingPlace.fromJson(j as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  @override
  Future<Map<String, BookingPlace>> favorites() async {
    try {
      final p = await SharedPreferences.getInstance();
      return (jsonDecode(p.getString('$_prefix.favorites') ?? '{}')
              as Map<String, dynamic>)
          .map(
            (k, j) =>
                MapEntry(k, BookingPlace.fromJson(j as Map<String, dynamic>)),
          );
    } catch (_) {
      return {};
    }
  }

  @override
  Future<void> remember(BookingPlace place) async {
    final old = await recent();
    final values = [
      place,
      ...old.where((p) => p.id != place.id),
    ].take(8).toList();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      '$_prefix.recent',
      jsonEncode(values.map((p) => p.toJson()).toList()),
    );
  }

  @override
  Future<void> favorite(String label, BookingPlace place) async {
    final values = await favorites();
    values[label] = place;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      '$_prefix.favorites',
      jsonEncode(values.map((k, p) => MapEntry(k, p.toJson()))),
    );
  }
}
