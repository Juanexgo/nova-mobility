# NOVA Mobility — Engineering case study

## Context

A mobility platform needs to coordinate riders, drivers and operations staff through booking, assignment and trip progress. NOVA Mobility models that flow in a local environment for Mérida, Mexico.

## Approach

Flutter apps serve riders and drivers. A Next.js console gives operations staff a view of activity, while a NestJS API coordinates trip states and sends updates over WebSockets. SQLite stores local development data.

The map experience supports MapLibre and Mapbox. Keeping a local map option makes the development workflow usable without depending on a commercial map provider.

## Product evidence

![Rider map](evidence/2026-12-21/01-web-mapbox-dark.jpg)

- [MapLibre view](evidence/2026-12-21/02-web-fallback-maplibre.jpg)
- [Native iOS map](evidence/2026-12-21/06-ios-mapbox-native.jpg)
- [Visual walkthrough · 9 seconds](media/visual-walkthrough.mp4)

## Outcome and current scope

The local lab demonstrates the booking and trip lifecycle with test data. Settlement is simulated. Commercial integrations and production infrastructure remain pending. See the [main README](../README.md) for local setup and project status.

## Technologies

Flutter, Next.js, NestJS, WebSockets, SQLite, MapLibre, Mapbox
