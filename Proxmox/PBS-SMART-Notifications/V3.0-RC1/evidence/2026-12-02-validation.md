# Evidencias de validacion - 2026-12-02

Resumen de salidas de consola aportadas por el operador. Las rutas de laboratorio, identificadores de incidentes y datos privados se omiten. No son resultados de CI. No se incluyen logs con mensajes reales.

| Componente | Resultado observado |
|---|---|
| Cola anterior | 2 alertas persistentes reenviadas al intento 91; 0 pendientes. Recepcion final de ambas no confirmada. |
| SMTP alternativo | Gmail acepto correo de prueba; el operador confirmo recepcion. Fallback automatico en staging y reintento tras fallo simulado: PASS. |
| SQLite | Migracion repetida, integridad, deduplicacion antes/despues de entrega, Message-ID estable y rollback de transaccion no confirmada: PASS. SIGKILL simulado con mensaje pendiente conservado. |
| SMART Inbox | Persistencia independiente, concurrencia, limites, replay, corrupcion preservada y transferencia a SQLite: PASS. |
| SMART adapter | 11 entradas, 8 conservadas, 3 duplicados descartados; contenido decodificado intacto. Integracion run-parts y unidad systemd transitoria: PASS. |
| Event Store | 7 eventos unicos, orden del incidente, exclusividad de worker, lote de cuatro, replay y corrupcion preservada: PASS. |
| Container Control | 7/7 escenarios simulados; RUNNING y Guard active comprobados realmente. |
| Storage Check | 11/11 escenarios simulados; cuatro comprobaciones reales saludables. |
| Watchdog Engine | Ciclo WARNING/CRITICAL/RECOVERED, reintentos, bloqueo reconstruido, independencia de SQLite, corrupcion y fallos de escritura inyectados: PASS. |
| Manual recovery | 7/7 escenarios simulados. |
| Recovery journal | 6/6 escenarios simulados. |
| Guard | 9/9 escenarios simulados. |
| systemd | 6 units/timers preparados y verificados con systemd-analyze. Despliegue pendiente. |
| Paquete original | 18/18 archivos de manifiesto e instalador verificados; precheck local PASS. |

SHA256 del archivo original exportado: `150c2c4fada77ea82fe0028b31f382f27a937791e32a52630624b519fbcc2692`. SHA256 del instalador original: `d781eccd95fa2251042ea634472e590e1a31d80135516b4a816d946d779955d5`.

La copia publica conserva el codigo de los componentes salvo la externalizacion de los identificadores en Storage Check. El manifiesto publico se ha regenerado. La instalacion y rollback del instalador no se han ejecutado en produccion. En la ultima salida del operador, PBS estaba running/healthy, restart policy no, montaje rw,noatime, cola 0 pendientes y servicios anteriores activos.

No se desconecto fisicamente el SSD ni se detuvo PBS para las pruebas simuladas. La causa raiz del incidente sigue sin confirmar.

## Revision integral del instalador

Laboratorio local con rutas temporales, Docker y systemctl simulados, SQLite de prueba y fallo inyectado en systemd-analyze. Resultados: precheck PASS; instalacion PASS; reinstalacion sin cambios PASS; rollback normal PASS; fallo inducido con retorno no cero y restauracion de componentes/timers PASS; rechazo de rollback con JSON pendiente y conservacion del archivo PASS; rollback tras retirar el evento sintetico PASS. El laboratorio no prueba systemd real, corte electrico, SIGKILL ni I/O fisico. Los tres archivos modificados se cotejaron por Git blob SHA con el commit 704cfb3. No se desplego aun en la Raspberry Pi.

## Despliegue real - 2026-12-02 (UTC-06:00)

Primer intento 14:20:47: systemd-analyze verify no encontro mnt-pbs.mount, una unidad generada desde fstab. El instalador retorno 1 y restauro versiones anteriores y protecciones, preservando SQLite. Se confirmo PBS healthy y cuatro servicios/timers anteriores activos. La unidad mount real estaba loaded/active en /run/systemd/generator/mnt-pbs.mount.

Correccion: systemd-analyze --generators=yes verify. No se retiro la dependencia de montaje. Segundo intento 14:21:34: exit 0, duracion 2.464 s. Los cinco servicios/timers de proteccion activos, tres timers programados, almacenamiento HEALTHY, SQLite 0 pendientes y 0 entregas registradas, PBS running/healthy y restart=no, journal de despliegue ausente. El instalador local tiene SHA256 7ddf2b92ee5548595e6e4a41a5199ea7a7c9fdaae683a7668dd59b3350b16239. La entrega de un nuevo correo por los servicios desplegados fue confirmada; ver validacion final. La variante publica de storage-check externaliza los identificadores y no fue la utilizada en el host. Sigue siendo RC1; no se declara causa raiz de la desconexion ni integridad de todos los backups.

## Validacion final del canal principal - 2026-12-02

Prueba real de extremo a extremo en el host desplegado: registro persistente en Durable Inbox, transferencia a SQLite y envio por el canal principal PBS. El journal registra `delivery channel=pbs` a las 14:26:42 y `after_attempt=1` a las 14:26:44 (UTC-06:00). El operador confirmo recepcion en Gmail mediante captura del correo de prueba. Cola: pending=0, bytes=0, previously_failed=0, delivered_history=1. PBS running/healthy. No se indujo fallo de almacenamiento ni se detuvo PBS. La prueba del fallback SMTP anterior fue en staging; no se repitio con PBS detenido en produccion. Cierra la validacion funcional de la candidata V3.0-RC1, no la investigacion del incidente de almacenamiento. No se afirma validacion de cortes electricos, fallos fisicos ni integridad de todos los snapshots. No se publica la captura por contener datos personales.
