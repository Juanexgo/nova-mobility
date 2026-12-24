import 'dart:async';
import 'package:flutter/material.dart';
import 'package:nova_design_system/nova_design_system.dart';
import 'package:nova_map_engine/nova_map_engine.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';
import 'booking_api.dart';
import 'booking_controller.dart';
import 'saved_places.dart';
import 'booking_activity.dart';
import 'booking_widgets.dart';
import '../payments/payment_api.dart';
import '../trips/realtime_client.dart';
import '../trips/trip_api.dart';
import '../trips/trip_screen.dart';

enum _SearchTarget { origin, destination, stop }

class BookingScreen extends StatefulWidget {
  const BookingScreen({
    super.key,
    required this.sessionId,
    required this.riderName,
    this.pickupLatitude,
    this.pickupLongitude,
    this.onBooked,
    this.api,
    this.memory,
  });
  final String sessionId, riderName;
  final double? pickupLatitude, pickupLongitude;
  final VoidCallback? onBooked;
  final BookingGateway? api;
  final PlaceMemory? memory;
  @override
  State<BookingScreen> createState() => _BookingScreenState();
}

class _BookingScreenState extends State<BookingScreen> {
  late final BookingController state;
  final query = TextEditingController(),
      entrance = TextEditingController(),
      preferences = TextEditingController();
  final map = NovaMapController();
  _SearchTarget target = _SearchTarget.destination;
  Timer? debounce, ticker;
  String? renderedRoute, mapError;
  bool perspective = true, tripLoading = false;
  @override
  void initState() {
    super.initState();
    state = BookingController(
      api: widget.api ?? BookingApi(sessionId: widget.sessionId),
      memory: widget.memory ?? SavedPlaces(widget.sessionId),
    );
    if (widget.pickupLatitude != null && widget.pickupLongitude != null) {
      state.origin = BookingPlace(
        id: 'selected-pickup',
        name: 'Punto de recogida seleccionado',
        address: 'Confirma el punto antes de reservar.',
        latitude: widget.pickupLatitude!,
        longitude: widget.pickupLongitude!,
        source: 'manual',
      );
    }
    state.addListener(updateMap);
    unawaited(state.loadMemory());
    ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && state.step == BookingStep.route) {
        setState(() {});
      }
    });
  }

  void updateMap() {
    final route = state.route;
    if (route != null && renderedRoute != route.id) {
      renderedRoute = route.id;
      unawaited(
        map.setRoute(
          route.coordinates.map((p) => GeoCoordinate(p[1], p[0])).toList(),
        ),
      );
    } else if (route == null && renderedRoute != null) {
      renderedRoute = null;
      unawaited(map.clearRoute());
    }
  }

  @override
  void dispose() {
    debounce?.cancel();
    ticker?.cancel();
    state.removeListener(updateMap);
    state.dispose();
    map.dispose();
    query.dispose();
    entrance.dispose();
    preferences.dispose();
    super.dispose();
  }

  void message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  Future<void> requestTrip() async {
    final booking = state.booking;
    if (booking == null || tripLoading) return;
    setState(() => tripLoading = true);
    try {
      final api = TripApi(sessionId: widget.sessionId);
      final trip = await api.request(
        quoteId: booking.quote.id,
        originLabel: booking.originLabel,
        destinationLabel: booking.destinationLabel,
        stops: booking.stopLabels,
      );
      if (!mounted) return;
      await Navigator.push<void>(
        context,
        MaterialPageRoute(
          builder: (_) => TripScreen(
            sessionId: widget.sessionId,
            api: api,
            initial: trip,
            realtime: RealtimeClient(sessionId: widget.sessionId),
            payments: PaymentApi(sessionId: widget.sessionId),
          ),
        ),
      );
    } catch (error) {
      if (mounted) message(tripError(error));
    } finally {
      if (mounted) setState(() => tripLoading = false);
    }
  }
  void choose(BookingPlace place) {
    debounce?.cancel();
    if (!state.demo && place.synthetic) {
      state.choose(place);
      return;
    }
    state.choose(
      place,
      pickup: target == _SearchTarget.origin,
      stop: target == _SearchTarget.stop,
    );
    if (target == _SearchTarget.stop && state.stops.length >= 3) {
      target = _SearchTarget.destination;
    }
    query.clear();
    unawaited(map.recenter(place.latitude, place.longitude));
    FocusScope.of(context).unfocus();
  }

  void search(String value) {
    debounce?.cancel();
    debounce = Timer(
      const Duration(milliseconds: 550),
      () => state.search(value),
    );
  }

  void changeTarget(_SearchTarget next) {
    setState(() => target = next);
    query.clear();
    unawaited(state.search(''));
  }

  void mapPick(GeoCoordinate p) {
    choose(
      BookingPlace(
        id: 'manual-${p.latitude}-${p.longitude}',
        name: target == _SearchTarget.origin
            ? 'Recogida elegida en mapa'
            : target == _SearchTarget.stop
            ? 'Parada elegida en mapa'
            : 'Destino elegido en mapa',
        address:
            '${p.latitude.toStringAsFixed(5)}, ${p.longitude.toStringAsFixed(5)}',
        latitude: p.latitude,
        longitude: p.longitude,
        source: 'manual',
      ),
    );
  }

  Future<void> schedule() async {
    final now = DateTime.now();
    final day = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: now,
      lastDate: now.add(const Duration(days: 30)),
    );
    if (day == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(now.add(const Duration(minutes: 15))),
    );
    if (time == null || !mounted) return;
    final date = DateTime(day.year, day.month, day.day, time.hour, time.minute);
    setState(() => state.scheduledAt = date);
  }

  Future<void> coordinates() async {
    final lat = TextEditingController(), lng = TextEditingController();
    final result = await showDialog<BookingPlace>(
      context: context,
      builder: (context) =>
          CoordinatePickerDialog(latitude: lat, longitude: lng),
    );
    await Future<void>.delayed(const Duration(milliseconds: 300));
    lat.dispose();
    lng.dispose();
    if (result != null && mounted) choose(result);
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: state,
    builder: (context, _) => Scaffold(
      appBar: AppBar(
        title: const Text('Tu siguiente destino'),
        actions: [
          IconButton(
            tooltip: 'Ver actividad local',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => Scaffold(
                  appBar: AppBar(title: const Text('Actividad local')),
                  body: BookingActivity(
                    sessionId: widget.sessionId,
                    api: widget.api,
                  ),
                ),
              ),
            ),
            icon: const Icon(Icons.history),
          ),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, bounds) {
            final wide = bounds.maxWidth >= 900;
            final panel = SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _environment(),
                  const SizedBox(height: 24),
                  if (state.step == BookingStep.search)
                    ..._searchContent()
                  else if (state.step == BookingStep.route)
                    ..._routeContent()
                  else
                    ..._confirmationContent(),
                ],
              ),
            );
            if (wide) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(width: 440, child: panel),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(0, 16, 16, 16),
                      child: _map(),
                    ),
                  ),
                ],
              );
            }
            return SingleChildScrollView(
              child: Column(
                children: [
                  SizedBox(
                    height: state.step == BookingStep.confirmed ? 180 : 240,
                    child: _map(),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _environment(),
                        const SizedBox(height: 22),
                        if (state.step == BookingStep.search)
                          ..._searchContent()
                        else if (state.step == BookingStep.route)
                          ..._routeContent()
                        else
                          ..._confirmationContent(),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    ),
  );
  Widget _environment() => NovaSurface(
    padding: const EdgeInsets.all(14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'ENTORNO LOCAL · SIN COBROS NI CONDUCTORES',
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w800,
            letterSpacing: 1,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          state.demo
              ? 'DEMO · Puntos, ruta y precios de prueba.'
              : 'Cartografía y rutas externas; la reserva y el precio son de prueba local.',
        ),
        if (state.step == BookingStep.search)
          Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Recorrido de prueba reproducible'),
              subtitle: const Text(
                'Actívalo para probar sin buscar direcciones reales.',
              ),
              value: state.demo,
              onChanged: state.busy
                  ? null
                  : (v) {
                      state.setDemo(v);
                      query.clear();
                      if (v) {
                        unawaited(state.search('demo'));
                      }
                    },
            ),
          ),
      ],
    ),
  );
  Widget _map() => ClipRRect(
    borderRadius: BorderRadius.circular(24),
    child: Stack(
      children: [
        Positioned.fill(
          child: NovaMap(
            controller: map,
            onExplore: () {},
            onFailure: (e) {
              if (mounted) setState(() => mapError = e);
            },
            onPick: state.step == BookingStep.search ? mapPick : null,
          ),
        ),
        Positioned(
          left: 16,
          right: 16,
          top: 16,
          child: PointerInterceptor(
            child: NovaSurface(
              padding: const EdgeInsets.all(12),
              child: Text(
                state.step == BookingStep.search
                    ? 'Haz clic en el mapa para elegir ${target == _SearchTarget.origin
                          ? 'la recogida'
                          : target == _SearchTarget.stop
                          ? 'una parada'
                          : 'el destino'}.'
                    : state.route?.synthetic == true
                    ? 'DEMO · Trazado sintético, no indicaciones viales'
                    : 'Vista de ruta · ${state.route?.source ?? 'Mérida'}',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
        Positioned(
          right: 16,
          bottom: 16,
          child: PointerInterceptor(
            child: IconButton.filled(
              tooltip: perspective ? 'Vista 2D' : 'Vista 3D',
              onPressed: () async {
                setState(() => perspective = !perspective);
                await map.setPerspective(perspective);
              },
              icon: Text(perspective ? '2D' : '3D'),
            ),
          ),
        ),
        if (mapError != null)
          Positioned(
            left: 16,
            right: 76,
            bottom: 16,
            child: PointerInterceptor(
              child: NovaSurface(
                padding: const EdgeInsets.all(10),
                child: Text(mapError!, style: const TextStyle(fontSize: 12)),
              ),
            ),
          ),
      ],
    ),
  );
  List<Widget> _searchContent() => [
    Text(
      '¿A dónde vamos, ${widget.riderName}?',
      style: Theme.of(context).textTheme.headlineMedium,
    ),
    const SizedBox(height: 18),
    _endpoint(
      'Recogida',
      state.origin,
      Icons.trip_origin,
      _SearchTarget.origin,
    ),
    const SizedBox(height: 8),
    _endpoint(
      'Destino',
      state.destination,
      Icons.location_on_outlined,
      _SearchTarget.destination,
    ),
    for (var i = 0; i < state.stops.length; i++)
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.more_vert),
        title: Text('Parada ${i + 1}: ${state.stops[i].name}'),
        trailing: IconButton(
          tooltip: 'Quitar parada ${i + 1}',
          onPressed: () => state.removeStop(i),
          icon: const Icon(Icons.close),
        ),
      ),
    if (state.stops.length < 3)
      TextButton.icon(
        onPressed: () => changeTarget(_SearchTarget.stop),
        icon: const Icon(Icons.add),
        label: const Text('Agregar parada intermedia'),
      ),
    const SizedBox(height: 12),
    TextField(
      controller: query,
      onChanged: search,
      onSubmitted: (s) => state.search(s),
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        labelText: target == _SearchTarget.origin
            ? 'Buscar recogida'
            : target == _SearchTarget.stop
            ? 'Buscar parada'
            : 'Buscar destino',
        prefixIcon: const Icon(Icons.search),
        suffixIcon: state.searching
            ? const Padding(
                padding: EdgeInsets.all(16),
                child: SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            : IconButton(
                tooltip: 'Coordenadas manuales',
                onPressed: coordinates,
                icon: const Icon(Icons.pin_drop_outlined),
              ),
      ),
    ),
    const SizedBox(height: 8),
    const Text(
      'Mérida y alrededores. Las búsquedas reales se envían a Photon. Los favoritos y recientes se guardan en este navegador.',
      style: TextStyle(fontSize: 11),
    ),
    if (state.results.isNotEmpty) ...[
      const SizedBox(height: 12),
      for (final place in state.results) _place(place),
    ],
    if (query.text.trim().length >= 2 &&
        !state.searching &&
        state.results.isEmpty &&
        state.error == null)
      const Padding(
        padding: EdgeInsets.symmetric(vertical: 14),
        child: Text(
          'Sin coincidencias. Prueba otro nombre o selecciona en el mapa.',
        ),
      ),
    if (query.text.isEmpty) ...[
      const SizedBox(height: 16),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final label in ['Casa', 'Trabajo'])
            ActionChip(
              avatar: Icon(
                label == 'Casa' ? Icons.home_outlined : Icons.work_outline,
                size: 18,
              ),
              label: Text(
                state.favorites.containsKey(label) ? label : 'Guardar $label',
              ),
              onPressed: () {
                final saved = state.favorites[label];
                if (saved != null) {
                  choose(saved);
                } else if (state.destination != null) {
                  unawaited(state.saveFavorite(label, state.destination!));
                } else {
                  message(
                    'Selecciona un destino y después guárdalo como $label.',
                  );
                }
              },
            ),
        ],
      ),
      if (state.destination != null)
        TextButton(
          onPressed: () => showModalBottomSheet<void>(
            context: context,
            builder: (context) => SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final label in ['Casa', 'Trabajo'])
                    ListTile(
                      title: Text('Guardar destino como $label'),
                      onTap: () {
                        unawaited(
                          state.saveFavorite(label, state.destination!),
                        );
                        Navigator.pop(context);
                      },
                    ),
                ],
              ),
            ),
          ),
          child: const Text('Actualizar favoritos con este destino'),
        ),
      if (state.recent.isNotEmpty) ...[
        const SizedBox(height: 18),
        const Text(
          'RECIENTES',
          style: TextStyle(
            fontSize: 11,
            letterSpacing: 1.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        for (final place in state.recent) _place(place),
      ],
    ],
    const SizedBox(height: 20),
    ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.schedule),
      title: Text(
        state.scheduledAt == null
            ? 'Salir ahora'
            : 'Programado: ${formatBookingDate(state.scheduledAt!)}',
      ),
      subtitle: const Text('Programación local; no garantiza un conductor.'),
      onTap: schedule,
      trailing: state.scheduledAt == null
          ? const Icon(Icons.chevron_right)
          : IconButton(
              tooltip: 'Quitar programación',
              onPressed: () => setState(() => state.scheduledAt = null),
              icon: const Icon(Icons.close),
            ),
    ),
    if (state.error != null) _error(),
    const SizedBox(height: 18),
    NovaButton(
      onPressed: state.busy || state.origin == null || state.destination == null
          ? null
          : () {
              FocusScope.of(context).unfocus();
              unawaited(state.preview());
            },
      loading: state.busy,
      child: const Text('Ver ruta y precio'),
    ),
  ];
  Widget _endpoint(
    String label,
    BookingPlace? place,
    IconData icon,
    _SearchTarget selection,
  ) => Material(
    color: Colors.transparent,
    child: InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => changeTarget(selection),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: target == selection
                ? NovaTokens.blue
                : Theme.of(context).dividerColor,
          ),
        ),
        child: Row(
          children: [
            Icon(icon, color: target == selection ? NovaTokens.blue : null),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: const TextStyle(fontSize: 11)),
                  Text(
                    place?.name ?? 'Elige en buscador o mapa',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  if (place != null && place.address.isNotEmpty)
                    Text(
                      place.address,
                      style: const TextStyle(fontSize: 11),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
  Widget _place(BookingPlace place) => Material(
    type: MaterialType.transparency,
    child: ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        place.synthetic ? Icons.science_outlined : Icons.location_on_outlined,
      ),
      title: Text(place.name),
      subtitle: Text(
        place.address,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      onTap: () => choose(place),
    ),
  );
  List<Widget> _routeContent() => [
    Text(
      'Elige cómo llegar.',
      style: Theme.of(context).textTheme.headlineMedium,
    ),
    const SizedBox(height: 12),
    Text('${state.origin!.name} → ${state.destination!.name}'),
    const SizedBox(height: 14),
    if (state.route != null)
      Wrap(
        spacing: 12,
        runSpacing: 8,
        children: [
          Chip(
            avatar: const Icon(Icons.route, size: 18),
            label: Text(
              '${(state.route!.distanceMeters / 1000).toStringAsFixed(1)} km',
            ),
          ),
          Chip(
            avatar: const Icon(Icons.schedule, size: 18),
            label: Text('${(state.route!.durationSeconds / 60).ceil()} min'),
          ),
        ],
      ),
    const Text(
      'Duración orientativa. Sin tráfico en tiempo real ni estimación de recogida: no hay conductores conectados.',
      style: TextStyle(fontSize: 11),
    ),
    if (state.routes.length > 1) ...[
      const SizedBox(height: 16),
      const Text(
        'RUTAS ALTERNATIVAS',
        style: TextStyle(fontSize: 11, letterSpacing: 1.2),
      ),
      RadioGroup<int>(
        groupValue: state.routeIndex,
        onChanged: (value) {
          if (!state.busy && value != null) {
            unawaited(state.selectRoute(value));
          }
        },
        child: Column(
          children: [
            for (var i = 0; i < state.routes.length; i++)
              RadioListTile<int>(
                value: i,
                enabled: !state.busy,
                title: Text(
                  'Ruta ${i + 1} · ${(state.routes[i].distanceMeters / 1000).toStringAsFixed(1)} km · ${(state.routes[i].durationSeconds / 60).ceil()} min',
                ),
              ),
          ],
        ),
      ),
    ],
    const SizedBox(height: 18),
    const Text(
      'CATEGORÍAS DE PRUEBA · SIN DISPONIBILIDAD REAL',
      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800),
    ),
    const SizedBox(height: 10),
    if (state.busy) const Center(child: CircularProgressIndicator()),
    for (final quote in state.quotes) _category(quote),
    const Padding(
      padding: EdgeInsets.only(top: 4),
      child: Text(
        'NOVA Black · Electric · Pet: no habilitadas. Requieren oferta elegible e integración operativa.',
        style: TextStyle(fontSize: 11),
      ),
    ),
    if (state.quote != null) ...[
      const SizedBox(height: 18),
      QuoteBreakdown(quote: state.quote!, now: state.now()),
      const SizedBox(height: 8),
      TextButton.icon(
        onPressed: state.busy || state.hasPendingRequest
            ? null
            : state.refreshQuotes,
        icon: const Icon(Icons.refresh),
        label: const Text('Actualizar cotización'),
      ),
    ],
    const SizedBox(height: 16),
    TextField(
      controller: entrance,
      enabled: !state.hasPendingRequest && !state.submitting,
      maxLength: 200,
      decoration: const InputDecoration(
        labelText: 'Entrada o puerta de recogida (opcional)',
      ),
    ),
    const SizedBox(height: 12),
    TextField(
      controller: preferences,
      enabled: !state.hasPendingRequest && !state.submitting,
      maxLength: 200,
      decoration: const InputDecoration(
        labelText: 'Preferencias (opcional)',
        helperText: 'No incluyas datos sensibles.',
      ),
    ),
    const SizedBox(height: 12),
    DropdownButtonFormField<String>(
      isExpanded: true,
      initialValue: state.paymentMethod,
      decoration: const InputDecoration(labelText: 'Método de prueba'),
      items: const [
        DropdownMenuItem(value: 'cash', child: Text('Efectivo · sin cobro')),
        DropdownMenuItem(
          value: 'test_card',
          child: Text('Tarjeta de prueba · sin datos bancarios'),
        ),
      ],
      onChanged: state.hasPendingRequest || state.submitting
          ? null
          : (value) {
              if (value != null) {
                setState(() => state.paymentMethod = value);
              }
            },
    ),
    if (state.hasPendingRequest && state.booking == null)
      const Padding(
        padding: EdgeInsets.only(top: 12),
        child: Text(
          'La confirmación está pendiente de respuesta. Reintentar conserva exactamente la primera solicitud para evitar duplicados. También puedes consultar Actividad.',
          style: TextStyle(fontSize: 12),
        ),
      ),
    const ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(Icons.science_outlined),
      title: Text('Sin cobro · prueba local'),
      subtitle: Text(
        'No se carga una tarjeta ni se solicita un conductor. Promociones y pagos se integrarán en fases posteriores.',
      ),
    ),
    if (state.scheduledAt != null)
      Text('Programación local: ${formatBookingDate(state.scheduledAt!)}'),
    if (state.error != null) _error(),
    const SizedBox(height: 18),
    NovaButton(
      onPressed: state.canConfirm
          ? () async {
              await state.confirm(
                entranceNote: entrance.text,
                preferences: preferences.text,
              );
              if (state.booking != null) {
                widget.onBooked?.call();
              }
            }
          : null,
      loading: state.submitting,
      child: const Text('Confirmar reserva de prueba'),
    ),
    const SizedBox(height: 8),
    TextButton(
      onPressed: state.submitting || state.hasPendingRequest
          ? null
          : state.edit,
      child: const Text('Cambiar trayecto'),
    ),
  ];
  Widget _category(BookingQuote quote) {
    final selected = state.category == quote.category;
    final data = switch (quote.category) {
      'comfort' => (
        'NOVA Comfort',
        '4 plazas · mayor espacio',
        Icons.airline_seat_recline_extra,
      ),
      'xl' => ('NOVA XL', '6 plazas · grupos', Icons.airport_shuttle_outlined),
      _ => ('NOVA Go', '4 plazas · esencial', Icons.directions_car_outlined),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: state.hasPendingRequest || state.submitting
              ? null
              : () => state.selectCategory(quote.category),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              color: selected ? NovaTokens.blue.withValues(alpha: .09) : null,
              border: Border.all(
                color: selected
                    ? NovaTokens.blue
                    : Theme.of(context).dividerColor,
                width: selected ? 2 : 1,
              ),
            ),
            child: Row(
              children: [
                Icon(data.$3, size: 34),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        data.$1,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text(data.$2, style: const TextStyle(fontSize: 11)),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    BookingQuote.money(quote.amountMinor),
                    textAlign: TextAlign.end,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _confirmationContent() => [
    const Icon(Icons.check_circle_outline, size: 56, color: NovaTokens.success),
    const SizedBox(height: 18),
    Text(
      'Reserva local guardada.',
      style: Theme.of(context).textTheme.headlineMedium,
    ),
    const SizedBox(height: 14),
    const Text(
      'Esta confirmación prueba el flujo de reserva. No se asignó un conductor ni se realizó un cobro.',
    ),
    const SizedBox(height: 20),
    SelectableText(
      'Referencia: ${state.booking!.id}',
      style: const TextStyle(fontSize: 12),
    ),
    const SizedBox(height: 14),
    Text('${state.booking!.originLabel} → ${state.booking!.destinationLabel}'),
    if (state.booking!.scheduledAt != null)
      Text('Programada: ${formatBookingDate(state.booking!.scheduledAt!)}'),
    const SizedBox(height: 12),
    Text(
      state.booking!.paymentMethod == 'test_card'
          ? 'Tarjeta de prueba · sin cobro'
          : 'Efectivo de prueba · sin cobro',
    ),
    const SizedBox(height: 18),
    QuoteBreakdown(
      quote: state.booking!.quote,
      showExpiry: false,
      now: state.now(),
    ),
    const SizedBox(height: 24),
    NovaButton(
      onPressed: tripLoading ? null : requestTrip,
      loading: tripLoading,
      child: const Text('Solicitar conductor de prueba'),
    ),
    const SizedBox(height: 8),
    const Text(
      'Abre un viaje sintético con este precio y busca un conductor conectado en NOVA Driver. Sin cobro.',
      style: TextStyle(fontSize: 12),
    ),
    const SizedBox(height: 18),
    NovaButton(
      onPressed: () => Navigator.pop(context),
      child: const Text('Volver a Home'),
    ),
    const SizedBox(height: 10),
    TextButton(
      onPressed: () => Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => Scaffold(
            appBar: AppBar(title: const Text('Actividad local')),
            body: BookingActivity(sessionId: widget.sessionId, api: widget.api),
          ),
        ),
      ),
      child: const Text('Ver o cancelar reserva local'),
    ),
  ];
  Widget _error() => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Semantics(
      liveRegion: true,
      child: Text(
        state.error!,
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
    ),
  );
}
