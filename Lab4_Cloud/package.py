"""Подготовить ZIP и спецификацию шлюза. В архив попадают только файлы функции."""
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED
import re
import sys

base = Path(__file__).resolve().parent
src = base / "function"
fn = sys.argv[1] if len(sys.argv)>1 else 'FUNCTION_ID'
if not re.fullmatch('[a-z0-9]{10,40}|FUNCTION_ID', fn):
    raise SystemExit("Ожидается идентификатор функции")
with ZipFile(base/'radmonitor-function.zip','w',ZIP_DEFLATED) as z:
    for pattern in ('index.py','requirements.txt','server/*.py','server/snapshot.json.gz',
                    'web/index.html','web/style.css','web/app.js','web/vendor/chart.umd.js','web/vendor/LICENSE.md'):
        for f in src.glob(pattern):
            z.write(f,f.relative_to(src).as_posix())
paths = ['/', '/assets/style.css','/assets/app.js','/assets/vendor/chart.umd.js',
         '/docs','/openapi.json','/stations','/stations/{station}/current',
         '/stations/{station}/history','/stations/{station}/measurements']
spec = 'openapi: 3.0.0\ninfo:\n  title: RadMonitor\n  version: 1.0.0\npaths:\n'
for route in paths:
    spec += f'  "{route}":\n    get:\n'
    if '{station}' in route:
        spec += """      parameters:
        - name: station
          in: path
          required: true
          schema:
            type: string
"""
    spec += f"""      x-yc-apigateway-integration:
        type: cloud_functions
        function_id: {fn}
        payload_format_version: "2.0"
      responses:
        "200":
          description: OK
"""
(base/'gateway.yaml').write_text(spec,encoding='utf-8')
print('radmonitor-function.zip, gateway.yaml')
