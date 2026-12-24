# Sistema visual NOVA

Identidad propia: geometría direccional, superficies amplias y movimiento sutil. El símbolo NOVA se centraliza para permitir cambios de nombre y marca.

| Token | Valor inicial |
| --- | --- |
| Obsidian | `#09090B` |
| Graphite | `#27272A` |
| Silver | `#A1A1AA` |
| Pearl | `#F5F5F4` |
| Electric Blue | `#2563EB` |
| Electric Blue oscuro (texto/enlaces) | `#60A5FA` |

Los estados de éxito, advertencia y error se definen semánticamente en el tema del paquete de diseño. El color nunca será el único indicador de estado. Mantener foco visible, etiquetas de lectores de pantalla, blancos táctiles amplios y escalado de texto sin truncar acciones esenciales.

### Contraste y accesibilidad (verificación 21 dic 2026)

- Tema claro: texto obsidiana sobre perla (18.24:1), enlaces/primario `#2563EB` sobre perla (4.74:1), error `#B91C1C` sobre perla (5.93:1), éxito `#15803D` sobre blanco/perla (5.02:1 / 4.60:1).
- Tema oscuro: primario `#60A5FA` sobre obsidiana (7.83:1) y grafito (5.86:1) —reemplaza a `#2563EB`, que daba 3.85:1 y no cumplía AA—; texto de éxito `#4ADE80` sobre grafito (8.55:1) y obsidiana (11.42:1); error `#FCA5A5` sobre obsidiana (10.48:1).
- Los botones rellenos `NovaButton` conservan azul `#2563EB` con texto blanco (5.17:1). `silver #A1A1AA` sobre perla es 2.35:1 y no se usa como texto.
- La prueba `semantic theme colors meet WCAG AA text contrast (4.5:1)` en `packages/mobile/design_system/test/design_system_test.dart` valida los tokens de ambos temas.
- Límite: la auditoría de accesibilidad fue web (árbol AX de Chrome + semántica Flutter + contraste calculado); no se ejecutó VoiceOver/TalkBack en dispositivo físico.

`packages/mobile/design_system` contiene tema claro/oscuro, símbolo y componentes comunes. Crear componentes conforme se necesiten; la lista de la visión completa no obliga a producir widgets vacíos. La galería permite inspección manual del sistema.

Manrope principal e Inter complementaria se incluyen localmente en design_system/assets/fonts, con licencias OFL. No se solicitan fuentes por red.

La Home preserva el espacio cartográfico: controles flotantes, panel inferior expandible y navegación que cede espacio al teclado, exploración y expansión. Los datos ausentes muestran estados vacíos. Una ilustración sin token se etiqueta como demo y no presenta ubicaciones ni conductores inventados.

Las transiciones deben respetar reducción de movimiento y no introducir esperas artificiales. Los 60/120 FPS, consumo de batería y tiempo de arranque son objetivos que requieren perfiles en dispositivos representativos, no garantías de esta entrega.
