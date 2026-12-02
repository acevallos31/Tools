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
