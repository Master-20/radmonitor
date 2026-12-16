"""Одинаковые проверки для локального обработчика и опубликованного шлюза."""
import json
from pathlib import Path
import sys
from urllib.parse import urlsplit
import requests

base = sys.argv[1].rstrip('/') if len(sys.argv)>1 else ''
if not base:
    sys.path.insert(0,str(Path(__file__).resolve().parent/'function'))
    from index import handler

def get(url,status=200):
    if base:
        response=requests.get(base+url,timeout=60)
        code,body=response.status_code,response.content.decode('utf-8')
    else:
        u=urlsplit(url)
        event={'version':'2.0','headers':{'host':'example.test'},'rawPath':u.path,
               'rawQueryString':u.query,'requestContext':{'http':{
                   'path':u.path,'method':'GET','sourceIp':'127.0.0.1'}}}
        response=handler(event,None)
        assert not response.get('isBase64Encoded'),url
        code,body=response['statusCode'],response['body']
    print(code,url)
    assert code==status,(url,body[:160])
    return json.loads(body) if url.startswith('/stations') else body

for path,mark in [('/','RadMonitor'),('/assets/app.js','loadTable'),('/assets/style.css','body'),
                  ('/assets/vendor/chart.umd.js','Chart.js'),('/docs','Swagger'),('/openapi.json','RadMonitor')]:
    assert mark in get(path),path
assert len(get('/stations')['stations'])==3
s='/stations/pointcast:10022/'
assert get(s+'current?demo=true')['cpm']==11
for period,n in [('day',None),('week',1995),('month',8551)]:
    result=get(s+'history?demo=true&period='+period)
    assert result['count'] and (not n or result['count']==n)
page=get(s+'measurements?demo=true&start=2026-12-09&end=2026-12-15&min_dose=0.15&max_dose=0.17&sort=dose_rate&order=desc&page=2&page_size=5')
assert (page['total'],page['pages'],page['items'][0]['time'])==(37,8,'2026-12-10T04:13:47Z')
get(s+'measurements?demo=true&min_dose=2&max_dose=1',422)
get('/stations/unknown/current?demo=true',404)
print('OK',page['items'][0])
