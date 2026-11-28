import { createServer } from "node:http";
import { routes } from "./routes.ts";

// Plain Node: turns each request into a web Request for routes.ts and writes back its Response. Bodies are small
// (a voice or a short clip), so they're read whole.
const MAX_BODY = 12_000_000;
const port = Number(process.env.PORT ?? 8080);

createServer(async (req, res) => {
  try {
    const url = new URL(req.url ?? "/", `http://${req.headers.host ?? "localhost"}`);
    const handler = routes[`${req.method} ${url.pathname}`];
    if (!handler) return void res.writeHead(404, { "content-type": "application/json" }).end('{"code":"not_found"}');

    const chunks: Buffer[] = [];
    let size = 0;
    for await (const chunk of req) {
      size += chunk.length;
      if (size > MAX_BODY) return void res.writeHead(413, { "content-type": "application/json" }).end('{"code":"too_big"}');
      chunks.push(chunk);
    }
    const headers = new Headers();
    for (const [k, v] of Object.entries(req.headers)) if (typeof v === "string") headers.set(k, v);
    const body = chunks.length ? Buffer.concat(chunks) : undefined;
    const response = await handler(new Request(url, { method: req.method, headers, body }));

    res.writeHead(response.status, Object.fromEntries(response.headers));
    res.end(Buffer.from(await response.arrayBuffer()));
  } catch (e) {
    console.error("request failed", e);
    if (!res.headersSent) res.writeHead(500, { "content-type": "application/json" });
    res.end('{"code":"failed"}');
  }
}).listen(port, () => console.log(`sleepyhead server on :${port}`));
