# Incidente PBS: indisponibilidad del almacenamiento (2026-11-28)

Estado: servicio y protecciones recuperados el 2026-12-02; causa raiz e integridad de respaldos pendientes. Horas locales UTC-06:00. Documento basado en salidas de consola del operador. Se omiten identificadores fisicos y direcciones privadas por tratarse de un repositorio publico.

## Impacto y cronologia

- 28 nov 21:14:01: PBS Docker termina ordenadamente (exit 0, OOMKilled=false) tras errores I/O en archivos jobstates.
- 21:14:02: pbs-guard.service queda inactivo. Su dependencia BindsTo del montaje es compatible con una parada protectora, pero no se conserva el registro que confirma el disparador.
- 21:15:56: se crea critical.lock; evidencia de activacion del bloqueo del watchdog.
- 2 dic: acceso publico HTTP 502; contenedor detenido y SSD EXT4 desmontado, aunque el dispositivo era detectable.
- SMART PASSED, sin sectores reasignados ni errores SMART reportados; no descarta fallos USB, puente JMS578, UAS, cable o alimentacion.
- e2fsck -p recupera journal, exit 0; e2fsck -fn posterior completa cinco pases sin inconsistencias.
- 10:02:58: montaje EXT4 rw,noatime, UUID validado; 71 GiB usados, 374 GiB disponibles.
- 10:03:37: watchdog registra RECOVERED y conserva bloqueo.
- PBS iniciado manualmente con Docker; healthy, HTTPS local y publico 200. Este arranque omitio el guard y no debe ser el procedimiento habitual.
- 10:04:44: cola registra reenvio de RECOVERED al segundo intento; recepcion final no confirmada.
- 10:07:58: evidencia archivada, bloqueo liberado y guard reactivado sin reiniciar PBS. Guard active (exited), PBS running/healthy, watchdog active, restart policy no, HTTPS 200.

## Inventario

Datastore data, ruta host /mnt/pbs/datastore/datastore, bind /mnt/pbs/datastore hacia /var/lib/proxmox-backup. Se encontraron 140 directorios de snapshots en 12 grupos (4 VM y 8 CT). Ultimo respaldo de los grupos diarios: 28 nov. No se encontraron snapshots diarios del 29 nov al 2 dic. Inventario no equivale a verificacion de integridad.

## Procedimiento de recuperacion

1. Mantener PBS detenido y comprobar que el dispositivo correcto no este montado. Validar identidad por UUID configurado y dispositivo by-id local.
2. Revisar SMART y ejecutar e2fsck -fn. Si procede, ejecutar e2fsck -p sobre el dispositivo desmontado; continuar solo tras resultado aceptable y comprobacion de solo lectura limpia.
3. Montar mediante fstab (mount /mnt/pbs), comprobar UUID, modo rw y directorio .chunks. Revisar registros de kernel.
4. Adquirir flock sobre /run/pbs-storage-watchdog.lock; archivar critical.lock y recovered.notified con metadatos en /var/backups/pbs-storage-incidents/ antes de liberar bloqueo. No eliminar evidencia.
5. Tras revision manual, liberar critical.lock y arrancar mediante systemctl start pbs-guard.service (no docker start directo). Si falla, restaurar bloqueo y mantener PBS detenido hasta diagnostico. Retirar marcador recovered.notified tras exito.
6. Confirmar guard active (exited), PBS healthy, watchdog timer activo, politica Docker no, HTTPS 200 y ausencia de nuevos errores. Verificar respaldos y recuperar trabajos omitidos sin solapar cargas intensivas.

Evidencia local de este incidente: /var/backups/pbs-storage-incidents/20261202-100758.

## Hallazgos y acciones pendientes

- Cola SQLite persistente conserva alertas, pero depende del helper de entrega dentro de PBS. Dos mensajes alcanzaron 90 intentos con espera de 3600 s; ambos mensajes se conservaron y fueron reenviados el 2 dic a las 10:13:22 y 10:13:23, intento 91. Cola posterior: 0 pendientes. Recepcion final de esos dos mensajes no confirmada. Canal independiente SMTP desarrollado y validado en staging, incluida recepcion real de un correo de prueba; despliegue pendiente.
- Journald estaba en modo volatile; registros del incidente no disponibles. El 2 dic a las 10:11 se habilito Storage=persistent mediante /etc/systemd/journald.conf.d/90-pbs-persistent.conf, SystemMaxUse=512M, SystemKeepFree=2G, MaxRetentionSec=30day y Compress=yes. Se confirmaron archivos persistentes, evento de prueba y uso aproximado de 67.8 MiB; no se ha probado reinicio.
- Investigar desconexion USB/SSD; throttled=0x0 al consultar no descarta eventos historicos.
- Verificar integridad de snapshots y recuperar respaldos omitidos.
- Mantener bloqueo manual, watchdog y politica Docker no. No se modificaron UAS, politica de reinicio ni sistema de correo durante esta recuperacion.

## Seguimiento del 2 de diciembre

- Se desarrollo y verifico en staging un sistema de alertas con inbox persistente, SQLite transaccional, claves de eventos, historial de entrega, SMTP directo como alternativa, watchdog modular, recuperacion manual y reconciliacion de recuperacion interrumpida. Los escenarios de fallo de Docker, almacenamiento y escritura fueron simulados; no se indujo un fallo fisico.
- El paquete candidato V3.0-RC1 fue exportado y su SHA256 y manifiesto interno verificados. El precheck local del instalador paso; el despliegue y rollback integral del instalador siguen pendientes. PBS en produccion permanecio healthy con restart policy no y cola vacia.
- La verificacion de snapshots, los respaldos omitidos y la causa raiz de la perdida del montaje siguen pendientes.

No se declara causa raiz confirmada ni incidente cerrado. Este cambio es exclusivamente documental.

## Despliegue de protecciones V3.0-RC1 (2 dic)

- 14:20:47: primer despliegue falla al validar una unidad mount generada por systemd. Rollback automatico restaura componentes, SQLite activa y protecciones. PBS sigue healthy.
- 14:21:34: segundo despliegue con systemd-analyze --generators=yes verify finaliza correctamente (exit 0, 2.464 s). Mount loaded/active, SSD rw, cinco servicios/timers de proteccion activos, tres timers programados, cola vacia, journal ausente, PBS healthy y restart=no.
- Codigo y evidencia: PR #8. La recepcion de una alerta nueva tras el despliegue fue confirmada. La causa raiz USB/SSD, integridad de snapshots y respaldos omitidos siguen abiertos; el despliegue de protecciones no equivale al cierre del incidente de almacenamiento.

## Validacion final del canal principal - 2026-12-02

Prueba real de extremo a extremo en el host desplegado: registro persistente en Durable Inbox, transferencia a SQLite y envio por el canal principal PBS. El journal registra `delivery channel=pbs` a las 14:26:42 y `after_attempt=1` a las 14:26:44 (UTC-06:00). El operador confirmo recepcion en Gmail mediante captura del correo de prueba. Cola: pending=0, bytes=0, previously_failed=0, delivered_history=1. PBS running/healthy. No se indujo fallo de almacenamiento ni se detuvo PBS. La prueba del fallback SMTP anterior fue en staging; no se repitio con PBS detenido en produccion. Cierra la validacion funcional de la candidata V3.0-RC1, no la investigacion del incidente de almacenamiento. No se afirma validacion de cortes electricos, fallos fisicos ni integridad de todos los snapshots. No se publica la captura por contener datos personales.
