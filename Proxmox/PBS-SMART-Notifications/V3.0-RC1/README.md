# PBS SMART Alerts and Storage Protection - V3.0-RC1

**Candidata RC1: pruebas integrales simuladas del instalador aprobadas; despliegue controlado en el host original completado el 2026-12-02. No es una version estable.**

Sistema externo para PBS Docker ARM64 en Raspberry Pi, sobre Debian 12/systemd. No modifica el codigo, la imagen ni el datastore de Proxmox Backup Server. Requiere la instalacion anterior funcional (PBS Guard, contenedor `pbs`, politicas de montaje y restart `no`, handler SMART, base SQLite y configuracion SMTP). No es un instalador de PBS desde cero.

## Arquitectura

- SMART -> Durable Inbox JSON -> SQLite.
- Storage Check + Container Control -> Watchdog Engine -> Event Store JSON -> SQLite.
- Alert Ingress transfiere las dos fuentes persistentes; Alert Delivery procesa la cola independientemente de Docker.
- El canal preferido es el helper PBS con protocolo `checked-delivery-v1`. Si el helper no esta disponible antes de intentar enviar, se utiliza SMTP Gmail directo con STARTTLS. No se cambia el correo nativo de PBS. No se usa el fallback inmediatamente tras un intento de entrega fallido, para limitar duplicados.
- WARNING en el primer fallo; CRITICAL en el segundo; RECOVERED solo tras detencion confirmada cuando existe bloqueo critico. La recuperacion requiere revision manual. El recovery journal permite reconciliar intentos de recuperacion interrumpidos.

## Configuracion local (no publicar)

La adaptacion de privacidad respecto del paquete local es la lectura del UUID y dispositivo desde `/etc/pbs-smart-alerts/storage.conf`, en lugar de incluirlos en el codigo. La adaptacion publica requiere precheck en el host. El archivo tiene exactamente dos lineas, en el orden del ejemplo, propietario root y modo 0600. No se ejecuta como codigo shell.

```sh
sudo install -d -m 700 /etc/pbs-smart-alerts
sudo install -m 600 config/storage.conf.example /etc/pbs-smart-alerts/storage.conf
sudoedit /etc/pbs-smart-alerts/storage.conf
findmnt -n -M /mnt/pbs -o UUID
ls -l /dev/disk/by-id/
```

El operador debe confirmar el UUID EXT4 y el enlace by-id del dispositivo correcto; no usar identificadores de ejemplo. Las rutas /mnt/pbs y /mnt/pbs/datastore/datastore/.chunks corresponden a la topologia probada. El Guard existente debe comprobar el mismo UUID y datastore, y conservar su drop-in de bloqueo critico. El fallback requiere el target habilitado smtp-pbs-alerts en /opt/pbs/config, smtp.gmail.com:587 STARTTLS, un destinatario literal y credenciales privadas propiedad de root con modo 0600 (o mas restrictivo). No copiar estas credenciales al repositorio.

## Verificacion

```sh
sha256sum -c SHA256SUMS
bash tests/smoke.sh
sudo bash install.sh --check
```

El modo check presupone una instalacion anterior operativa. No ejecuta el despliegue. La prueba smoke utiliza un directorio temporal y forwarder simulado, sin tocar Docker ni enviar correo.

## Despliegue y rollback

Los modos `--install` y `--rollback [backup-directory]` superaron pruebas con servicios simulados. En el host original, ejecutar solo durante una ventana controlada, sin trabajos PBS activos, con acceso administrativo y comprobaciones de salud. El despliegue real y la variante publica de storage-check requieren precheck local. Consultar `docs/deployment-review.md` para las limitaciones de recuperacion. La cola SQLite viva y los eventos persistentes no se restauran desde una copia antigua. El paquete original local sigue intacto.

## Evidencia y limites

Consultar `evidence/2026-12-02-validation.md` y `CHANGELOG.md`. El historial de deduplicacion dura 90 dias. La entrega SMTP es al menos una vez, no exactamente una vez; un fallo despues de DATA aceptado y antes del commit SQLite puede ocasionar duplicados. Los limites y fallos del NVMe fisico impiden prometer persistencia ilimitada. Las pruebas de almacenamiento, Docker y apagones son simuladas; la recepcion del SMTP alternativo fue confirmada con un correo real de prueba. No se ha verificado aun la integridad de todos los snapshots ni la causa raiz de la desconexion del almacenamiento.


## Despliegue real - 2026-12-02 (UTC-06:00)

Primer intento 14:20:47: systemd-analyze verify no encontro mnt-pbs.mount, una unidad generada desde fstab. El instalador retorno 1 y restauro versiones anteriores y protecciones, preservando SQLite. Se confirmo PBS healthy y cuatro servicios/timers anteriores activos. La unidad mount real estaba loaded/active en /run/systemd/generator/mnt-pbs.mount.

Correccion: systemd-analyze --generators=yes verify. No se retiro la dependencia de montaje. Segundo intento 14:21:34: exit 0, duracion 2.464 s. Los cinco servicios/timers de proteccion activos, tres timers programados, almacenamiento HEALTHY, SQLite 0 pendientes y 0 entregas registradas, PBS running/healthy y restart=no, journal de despliegue ausente. El instalador local tiene SHA256 7ddf2b92ee5548595e6e4a41a5199ea7a7c9fdaae683a7668dd59b3350b16239. La entrega de un nuevo correo por los servicios desplegados fue confirmada; ver validacion final. La variante publica de storage-check externaliza los identificadores y no fue la utilizada en el host. Sigue siendo RC1; no se declara causa raiz de la desconexion ni integridad de todos los backups.

## Validacion final del canal principal - 2026-12-02

Prueba real de extremo a extremo en el host desplegado: registro persistente en Durable Inbox, transferencia a SQLite y envio por el canal principal PBS. El journal registra `delivery channel=pbs` a las 14:26:42 y `after_attempt=1` a las 14:26:44 (UTC-06:00). El operador confirmo recepcion en Gmail mediante captura del correo de prueba. Cola: pending=0, bytes=0, previously_failed=0, delivered_history=1. PBS running/healthy. No se indujo fallo de almacenamiento ni se detuvo PBS. La prueba del fallback SMTP anterior fue en staging; no se repitio con PBS detenido en produccion. Cierra la validacion funcional de la candidata V3.0-RC1, no la investigacion del incidente de almacenamiento. No se afirma validacion de cortes electricos, fallos fisicos ni integridad de todos los snapshots. No se publica la captura por contener datos personales.
