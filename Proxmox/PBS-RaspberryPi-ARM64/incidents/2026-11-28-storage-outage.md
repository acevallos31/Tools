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

- Cola SQLite persistente conserva alertas, pero depende del helper de entrega dentro de PBS. Dos mensajes alcanzaron 90 intentos con espera de 3600 s; entrega final pendiente de comprobar. Evaluar canal critico independiente sin sustituir cola existente.
- Journald Storage=volatile; registros del incidente no disponibles. Evaluar persistencia limitada en NVMe (512M, 30 dias como propuesta, no implementada).
- Investigar desconexion USB/SSD; throttled=0x0 al consultar no descarta eventos historicos.
- Verificar integridad de snapshots y recuperar respaldos omitidos.
- Mantener bloqueo manual, watchdog y politica Docker no. No se modificaron UAS, politica de reinicio ni sistema de correo durante esta recuperacion.

No se declara causa raiz confirmada ni incidente cerrado. Este cambio es exclusivamente documental.
