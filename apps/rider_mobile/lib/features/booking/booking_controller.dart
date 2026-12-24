import 'dart:math';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'booking_api.dart';
import 'saved_places.dart';

enum BookingStep { search, route, confirmed }

class BookingController extends ChangeNotifier {
  BookingController({
    required this.api,
    required this.memory,
    DateTime Function()? now,
  }) : now = now ?? DateTime.now;
  final BookingGateway api;
  final PlaceMemory memory;
  final DateTime Function() now;
  BookingStep step = BookingStep.search;
  BookingPlace? origin, destination;
  final List<BookingPlace> stops = [];
  List<BookingPlace> results = [], recent = [];
  Map<String, BookingPlace> favorites = {};
  List<BookingRoute> routes = [];
  List<BookingQuote> quotes = [];
  int routeIndex = 0;
  String category = 'nova', paymentMethod = 'cash';
  bool demo = false, busy = false, searching = false, submitting = false;
  String? error;
  DateTime? scheduledAt;
  LocalBooking? booking;
  int _searchGeneration = 0;
  String? _submissionKey;
  _PendingRequest? _pending;
  bool get hasPendingRequest => _pending != null;
  bool _disposed = false;
  BookingRoute? get route => routes.isEmpty ? null : routes[routeIndex];
  BookingQuote? get quote {
    for (final q in quotes) {
      if (q.category == category) return q;
    }
    return null;
  }

  bool get canConfirm =>
      !busy &&
      !submitting &&
      (hasPendingRequest || (quote != null && !quote!.expired(now())));
  void emit() {
    if (!_disposed) notifyListeners();
  }

  Future<void> loadMemory() async {
    recent = await memory.recent();
    favorites = await memory.favorites();
    emit();
  }

  void setDemo(bool value) {
    if (busy || submitting || hasPendingRequest) return;
    demo = value;
    origin = null;
    destination = null;
    stops.clear();
    results = [];
    routes = [];
    quotes = [];
    step = BookingStep.search;
    error = null;
    _searchGeneration++;
    emit();
  }

  Future<void> search(String query) async {
    final generation = ++_searchGeneration;
    if (query.trim().length < 2) {
      results = [];
      searching = false;
      emit();
      return;
    }
    searching = true;
    error = null;
    emit();
    try {
      final found = await api.search(query.trim(), demo: demo);
      if (generation == _searchGeneration) {
        results = found;
      }
    } catch (e) {
      if (generation == _searchGeneration) {
        error = bookingError(e);
        results = [];
      }
    } finally {
      if (generation == _searchGeneration) {
        searching = false;
        emit();
      }
    }
  }

  void choose(BookingPlace place, {bool pickup = false, bool stop = false}) {
    if (hasPendingRequest || submitting || busy) return;
    if (!demo && place.synthetic) {
      error = 'Activa el recorrido de prueba para usar puntos demo guardados.';
      emit();
      return;
    }
    if (stop) {
      if (stops.length < 3) stops.add(place);
    } else if (pickup) {
      origin = place;
    } else {
      destination = place;
    }
    results = [];
    routes = [];
    quotes = [];
    error = null;
    _searchGeneration++;
    searching = false;
    emit();
  }

  void removeStop(int index) {
    if (busy || submitting || hasPendingRequest) return;
    stops.removeAt(index);
    routes = [];
    quotes = [];
    emit();
  }

  Future<void> saveFavorite(String label, BookingPlace place) async {
    try {
      await memory.favorite(label, place);
      favorites = await memory.favorites();
      emit();
    } catch (_) {
      error = 'No se pudo guardar el favorito en este navegador.';
      emit();
    }
  }

  Future<void> preview() async {
    if (busy || submitting || hasPendingRequest) return;
    if (origin == null || destination == null) {
      error = 'Selecciona un origen y un destino.';
      emit();
      return;
    }
    busy = true;
    error = null;
    emit();
    try {
      routes = await api.routes(
        origin!,
        destination!,
        demo: demo,
        stops: List.of(stops),
      );
      if (routes.isEmpty) {
        throw StateError('empty routes');
      }
      routeIndex = 0;
      await _quotes();
      step = BookingStep.route;
      try {
        await memory.remember(destination!);
        recent = await memory.recent();
      } catch (_) {
        /* Booking remains usable when browser preference storage is unavailable. */
      }
    } catch (e) {
      error = bookingError(e);
      routes = [];
      quotes = [];
    } finally {
      busy = false;
      emit();
    }
  }

  Future<void> _quotes() async {
    final id = route!.id;
    quotes = await Future.wait(
      ['nova', 'comfort', 'xl'].map((c) => api.quote(id, c)),
    );
    _submissionKey = null;
  }

  Future<void> selectRoute(int index) async {
    if (busy || submitting || hasPendingRequest || index == routeIndex) return;
    busy = true;
    error = null;
    routeIndex = index;
    quotes = [];
    emit();
    try {
      await _quotes();
    } catch (e) {
      error = bookingError(e);
    } finally {
      busy = false;
      emit();
    }
  }

  void selectCategory(String value) {
    if (hasPendingRequest || submitting || busy) return;
    category = value;
    _submissionKey = null;
    emit();
  }

  void edit() {
    if (hasPendingRequest || submitting || busy) return;
    step = BookingStep.search;
    error = null;
    emit();
  }

  Future<void> refreshQuotes() async {
    if (route == null || busy || submitting || hasPendingRequest) return;
    busy = true;
    error = null;
    emit();
    try {
      await _quotes();
    } catch (e) {
      error = bookingError(e);
    } finally {
      busy = false;
      emit();
    }
  }

  Future<void> confirm({
    String entranceNote = '',
    String preferences = '',
  }) async {
    if (submitting || booking != null) return;
    if (!canConfirm) {
      error = 'La cotización venció. Actualiza el precio antes de confirmar.';
      emit();
      return;
    }
    if (!hasPendingRequest &&
        scheduledAt != null &&
        (!scheduledAt!.isAfter(now().add(const Duration(minutes: 5))) ||
            scheduledAt!.isAfter(now().add(const Duration(days: 30))))) {
      error = 'Programa entre 5 minutos y 30 días a partir de ahora.';
      emit();
      return;
    }
    submitting = true;
    error = null;
    emit();
    try {
      final random = Random.secure();
      _submissionKey ??=
          'nova-${now().microsecondsSinceEpoch}-${List.generate(16, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0')).join()}';
      _pending ??= _PendingRequest(
        quote: quote!,
        originLabel: origin!.name,
        destinationLabel: destination!.name,
        scheduledAt: scheduledAt,
        entranceNote: entranceNote,
        preferences: preferences,
        stopLabels: stops.map((p) => p.name).toList(),
        paymentMethod: paymentMethod,
      );
      final pending = _pending!;
      booking = await api.confirm(
        quote: pending.quote,
        idempotencyKey: _submissionKey!,
        originLabel: pending.originLabel,
        destinationLabel: pending.destinationLabel,
        scheduledAt: pending.scheduledAt,
        entranceNote: pending.entranceNote,
        preferences: pending.preferences,
        stopLabels: pending.stopLabels,
        paymentMethod: pending.paymentMethod,
      );
      step = BookingStep.confirmed;
    } catch (e) {
      if (e is DioException &&
          [400, 401, 403, 404, 410, 422].contains(e.response?.statusCode)) {
        _pending = null;
        _submissionKey = null;
      }
      error = bookingError(e);
    } finally {
      submitting = false;
      emit();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _searchGeneration++;
    super.dispose();
  }
}

class _PendingRequest {
  const _PendingRequest({
    required this.quote,
    required this.originLabel,
    required this.destinationLabel,
    required this.scheduledAt,
    required this.entranceNote,
    required this.preferences,
    required this.stopLabels,
    required this.paymentMethod,
  });
  final BookingQuote quote;
  final String originLabel,
      destinationLabel,
      entranceNote,
      preferences,
      paymentMethod;
  final DateTime? scheduledAt;
  final List<String> stopLabels;
}
