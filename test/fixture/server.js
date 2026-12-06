// A stand-in for a Vite dev server: it answers /@vite/client, binds 127.0.0.1 only, and refuses
// unknown Host headers the way Vite does, allowing the name in __VITE_ADDITIONAL_SERVER_ALLOWED_HOSTS.
import { createServer } from 'node:http';

const allowed = new Set(['localhost', '127.0.0.1', process.env.__VITE_ADDITIONAL_SERVER_ALLOWED_HOSTS]);
const port = Number(process.env.FIXTURE_PORT ?? 5391);

createServer((req, res) => {
	const host = (req.headers.host ?? '').replace(/:\d+$/, '');
	if (!allowed.has(host)) {
		res.writeHead(403).end('Blocked request');
		return;
	}
	res.writeHead(200, { 'content-type': 'text/plain' }).end(req.url === '/@vite/client' ? '// client' : 'home');
}).listen(port, '127.0.0.1', () => console.log(`fixture ready on http://127.0.0.1:${port}/`));
