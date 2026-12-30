"""Check local argosbx inbounds, never start or edit the server."""
import json
import os
import shutil
import socket
import ssl
import subprocess as sp
import sys
import tempfile
import time
from pathlib import Path

ROOT = Path.home() / 'agsbx'
HOST = '127.0.0.1'
SKIP = {'shadowsocks', 'socks', 'socks5'}


def read(name):
    return (ROOT / name).read_text().strip()


def cert_name(path):
    cert = ssl._ssl._test_decode_cert(path)
    for typ, name in cert.get('subjectAltName', []):
        if typ == 'DNS':
            return name.replace('*.', 'test.')
    return 'localhost'


def client(node, xray, port):
    # Connect only to this machine, not addresses from a subscription.
    addr = '::1' if node.get('listen') == '::' else HOST
    if node.get('listen') not in (None, '', HOST, '::1', '::', '0.0.0.0'):
        raise NotImplementedError('非回环或通配监听')
    if node.get('listen') == '::1':
        addr = '::1'
    if xray:
        if node['protocol'] != 'vless':
            raise NotImplementedError('非 VLESS')
        settings = node['settings']
        user = settings['clients'][0]
        stream = node['streamSettings'].copy()
        enc = 'none' if settings.get('decryption') == 'none' else read('xrk/enkey')
        peer = dict(address=addr, port=node['port'], id=user['id'], flow=user.get('flow', ''), encryption=enc)
        if 'realitySettings' in stream:
            r = stream['realitySettings']
            stream['realitySettings'] = dict(serverName=r['serverNames'][0], fingerprint='chrome',
                publicKey=read('xrk/public_key'), shortId=r['shortIds'][0])
        if 'tlsSettings' in stream:
            tls = stream['tlsSettings']
            path = tls['certificates'][0]['certificateFile']
            stream['tlsSettings'] = dict(serverName=cert_name(path), alpn=tls['alpn'],
                certificates=[dict(usage='verify', certificateFile=path)])
        out = dict(protocol='vless', settings=peer, streamSettings=stream)
        inbound = dict(protocol='dokodemo-door', listen=HOST, port=port,
                       settings=dict(address='example.com', port=443, network='tcp'))
    else:
        kind = node['type']
        out = dict(type=kind, server=addr, server_port=node['listen_port'])
        if kind == 'snell':
            out.update(version=node['version'], psk=node['psk'], mode=node['mode'], reuse=True)
        elif kind == 'vmess':
            out.update(uuid=node['users'][0]['uuid'], security='auto', transport=node['transport'])
        elif kind in ('anytls', 'hysteria2', 'tuic', 'naive'):
            user = node['users'][0]
            out.update(password=user['password'])
            if kind == 'tuic':
                out.update(uuid=user['uuid'], congestion_control='bbr')
            if kind == 'naive':
                out.update(username=user['username'])
            tls = node['tls']
            if 'reality' in tls:
                out['tls'] = dict(enabled=True, server_name=tls['server_name'],
                    utls=dict(enabled=True, fingerprint='chrome'), reality=dict(enabled=True,
                    public_key=read('sbk/public_key'), short_id=tls['reality']['short_id'][0]))
            else:
                path = tls['certificate_path']
                out['tls'] = dict(enabled=True, server_name=cert_name(path), certificate_path=path)
                if 'alpn' in tls:
                    out['tls']['alpn'] = tls['alpn']
        else:
            raise NotImplementedError('不支持的入站类型')
        inbound = dict(type='direct', listen=HOST, listen_port=port,
                       override_address='example.com', override_port=443)
    return dict(inbounds=[inbound], outbounds=[out])


def probe(node, binary, xray):
    with socket.socket() as sock:
        sock.bind((HOST, 0))
        port = sock.getsockname()[1]
    cfg = client(node, xray, port)
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp) / 'client.json'
        path.write_text(json.dumps(cfg))
        with sp.Popen([str(binary), 'run', '-c', str(path)], cwd=tmp,
                      stdout=sp.DEVNULL, stderr=sp.DEVNULL) as child:
            try:
                for _ in range(40):
                    time.sleep(.1)
                    if child.poll() is not None:
                        return '失败：客户端启动异常，请检查版本和配置'
                    try:
                        with socket.create_connection((HOST, port), .1):
                            break
                    except OSError:
                        continue
                else:
                    return '失败：客户端启动超时'
                result = sp.run(['curl', '-q', '--noproxy', '*', '-fsS', '-m', '12',
                    '--connect-to', f'example.com:443:{HOST}:{port}', 'https://example.com/'],
                    capture_output=True, timeout=15)
                if result.returncode:
                    return f'失败：HTTPS 请求错误 curl={result.returncode}'
                if child.poll() is not None or b'Example Domain' not in result.stdout:
                    return '失败：客户端退出或响应内容异常'
                return '通过：HTTPS 正文匹配'
            finally:
                if child.poll() is None:
                    child.terminate()
                    try:
                        child.wait(timeout=3)
                    except sp.TimeoutExpired:
                        child.kill()


def health(node, binary, xray):
    if not os.access(binary, os.X_OK):
        return '失败：缺少可执行内核'
    port = int(node['port' if xray else 'listen_port'])
    udp = node.get('type') in ('tuic', 'hysteria2') or node.get('tag') == 'xhttp-h3'
    result = sp.run(['ss', '-Hlnp' + ('u' if udp else 't'), 'sport', '=', ':' + str(port)],
                    capture_output=True, text=True, timeout=4)
    if result.returncode:
        return '跳过：无法查询监听'
    if not result.stdout.strip():
        return '失败：端口未监听'
    if f'"{binary.name}"' not in result.stdout:
        return '跳过：端口占用者不匹配或不可见'
    return '通过：内核监听中（未验握手）'


def main(active):
    tool = 'curl' if active else 'ss'
    if not shutil.which(tool):
        print('缺少依赖：', tool)
        return 2
    counts = {'通过': 0, '失败': 0, '跳过': 0}
    for xray, name, file in [(True, 'xray', 'xr.json'), (False, 'sing-box', 'sb.json')]:
        binary = ROOT / name
        if not (ROOT / file).exists():
            print(file, '没有本地配置')
            continue
        try:
            nodes = json.loads(read(file))['inbounds']
            if not isinstance(nodes, list) or not all(isinstance(n, dict) for n in nodes):
                raise ValueError
        except (ValueError, OSError, KeyError, TypeError):
            print(file, '配置读取失败')
            counts['失败'] += 1
            continue
        for node in nodes:
            kind = node.get('protocol' if xray else 'type', '')
            tag = ascii(node.get('tag', kind))[:48]
            try:
                if kind in SKIP:
                    msg = '跳过：SS / SOCKS'
                elif not os.access(binary, os.X_OK):
                    msg = '失败：缺少内核'
                else:
                    msg = (probe if active else health)(node, binary, xray)
            except NotImplementedError as e:
                msg = '跳过：' + str(e)
            except (KeyError, IndexError, TypeError, ValueError, OSError, AttributeError):
                msg = '失败：请检查字段、证书或本地文件'
            except sp.TimeoutExpired:
                msg = '失败：超时'
            print(name, tag, msg, flush=True)
            counts[msg[:2]] += 1
    print('  '.join(f'{key} {val}' for key, val in counts.items()))
    if not sum(counts.values()):
        print('未发现可检查节点，请先配置服务')
    return 1 if counts['失败'] else (0 if counts['通过'] else 2)


if __name__ == '__main__':
    try:
        sys.exit(main(sys.argv[1:] == ['test']))
    except KeyboardInterrupt:
        sys.exit(130)
