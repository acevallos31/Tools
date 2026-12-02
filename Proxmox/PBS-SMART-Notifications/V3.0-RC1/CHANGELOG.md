# Changelog

## V3.0-RC1 - 2026-12-02 (candidata)

- Canal alternativo SMTP directo independiente de Docker, conservando el helper V2.0-RC1 como canal principal.
- Cola SQLite WAL/FULL, admision transaccional, claves de eventos, Message-ID estable y registro de entregas de 90 dias.
- Durable Inbox SMART, Event Store de almacenamiento, locks separados, procesamiento por lotes y conservacion de eventos corruptos.
- Watchdog modular, comprobaciones de UUID/dispositivo/montaje rw/metadatos, estado persistente, detencion confirmada, bloqueo manual y reconciliacion de recuperacion interrumpida.
- Servicios y timers separados, instalador de actualizacion con backup y rollback en revision.
- Publicacion saneada: UUID y by-id se suministran mediante configuracion local. Manifiesto regenerado para los archivos publicados.
- Pendiente: resolver hallazgos del instalador, validar despliegue/rollback real y revisar snapshots y causa raiz del incidente.
