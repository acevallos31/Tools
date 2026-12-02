# Changelog

## V3.0-RC1 - 2026-12-02 (candidata)

- Canal alternativo SMTP directo independiente de Docker, conservando el helper V2.0-RC1 como canal principal.
- Cola SQLite WAL/FULL, admision transaccional, claves de eventos, Message-ID estable y registro de entregas de 90 dias.
- Durable Inbox SMART, Event Store de almacenamiento, locks separados, procesamiento por lotes y conservacion de eventos corruptos.
- Watchdog modular, comprobaciones de UUID/dispositivo/montaje rw/metadatos, estado persistente, detencion confirmada, bloqueo manual y reconciliacion de recuperacion interrumpida.
- Servicios y timers separados, instalador de actualizacion con backup y rollback en revision.
- Publicacion saneada: UUID y by-id se suministran mediante configuracion local. Manifiesto regenerado para los archivos publicados.
- Pendiente: resolver hallazgos del instalador, validar despliegue/rollback real y revisar snapshots y causa raiz del incidente.

### Revision del instalador - 2026-12-02

- Lock exclusivo de despliegue, journal persistente, parada comprobada de timers, restauracion ante errores controlados, precheck SQLite read-only y rechazo de rollback con eventos persistentes pendientes.
- SMART se pausa brevemente durante el reemplazo de componentes y se vuelve a iniciar. PBS no se reinicia deliberadamente.
- Watchdog registra hasta cuatro eventos por ejecucion, evita doble proteccion en reconciliacion y dispone de 600 segundos de timeout.
- Instalacion, reinstalacion, rollback, fallo de validacion inducido y rechazo con pendientes aprobados en laboratorio simulado. Validacion de systemd real pendiente.

- Despliegue real aprobado tras corregir la validacion systemd con --generators=yes. Rollback automatico confirmado en el primer intento; segundo intento exitoso. Se conserva la denominacion RC1.
