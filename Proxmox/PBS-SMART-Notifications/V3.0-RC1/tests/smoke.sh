#!/bin/bash
set -euo pipefail
umask 077
BASE=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
LAB=$(mktemp -d)
trap 'rm -rf "$LAB"' EXIT
install -d -m 700 "$LAB/spool" "$LAB/inbox" "$LAB/events"
export PBS_SMART_QUEUE_DIR="$LAB/spool"
export PBS_SMART_PROTOCOL_CHECK=/usr/bin/false
export PBS_SMART_FORWARDER=/usr/bin/false
export PBS_SMART_SMTP_FALLBACK=/usr/bin/false
printf 'From: root@localhost\nTo: root@localhost\nSubject: Smoke test\n\nTest body\n' > "$LAB/message"
Q="$BASE/bin/pbs-smart-queue"
I="$BASE/bin/pbs-smart-inbox"
E="$BASE/bin/pbs-watchdog-events"
"$I" --directory "$LAB/inbox" --queue "$Q" record "$LAB/message" --event-key smoke:smart
"$I" --directory "$LAB/inbox" --queue "$Q" record "$LAB/message" --event-key smoke:smart
"$I" --directory "$LAB/inbox" --queue "$Q" flush
"$E" --directory "$LAB/events" --queue "$Q" record smoke WARNING "Smoke warning"
"$E" --directory "$LAB/events" --queue "$Q" flush
"$Q" run
python3 - "$LAB" <<'PY'
import sqlite3, sys
from pathlib import Path
with sqlite3.connect(Path(sys.argv[1]) / 'spool/queue.sqlite3') as db:
    assert db.execute('PRAGMA integrity_check').fetchall() == [('ok',)]
    assert db.execute('SELECT count(*), sum(attempts) FROM mail_queue').fetchone() == (2, 2)
    assert db.execute('SELECT count(*) FROM mail_delivered').fetchone() == (0,)
PY
export PBS_SMART_SMTP_FALLBACK=/usr/bin/true
python3 - "$LAB" <<'PY'
import sqlite3, sys
from pathlib import Path
with sqlite3.connect(Path(sys.argv[1]) / 'spool/queue.sqlite3') as db:
    db.execute('UPDATE mail_queue SET next_attempt_at=0')
PY
"$Q" run
"$Q" enqueue "$LAB/message" --event-key smoke:smart
python3 - "$LAB" <<'PY'
import sqlite3, sys
from pathlib import Path
with sqlite3.connect(Path(sys.argv[1]) / 'spool/queue.sqlite3') as db:
    assert db.execute('PRAGMA integrity_check').fetchall() == [('ok',)]
    assert db.execute('SELECT count(*) FROM mail_queue').fetchone() == (0,)
    assert db.execute('SELECT count(*) FROM mail_delivered').fetchone() == (2,)
PY
printf 'Smoke test: PASS\n'
