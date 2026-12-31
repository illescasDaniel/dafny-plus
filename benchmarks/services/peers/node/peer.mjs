// The same as src/Services.dfy, with the usual libraries of Node.
import { createSecretKey, generateKeyPairSync, randomBytes } from "node:crypto";
import jwt from "jsonwebtoken";
import nodemailer from "nodemailer";
import { Logger, makeWorkerUtils, run } from "graphile-worker";
import pg from "pg";
import * as boss from "pg-boss";

const [, , what, where] = process.argv, numbers = [];

if (what === "tokens") {
  const claims = { sub: "user-12345", exp: 2_000_000_000, iss: "https://accounts.example.com", aud: "shop", iat: 1_700_000_000 };
  const secret = createSecretKey(randomBytes(32));
  for (const round of [0, 1]) for (const algorithm of ["HS256", "ES256", "RS256"]) {
    const pair = algorithm === "HS256" ? { privateKey: secret, publicKey: secret }
      : algorithm === "ES256" ? generateKeyPairSync("ec", { namedCurve: "P-256" }) : generateKeyPairSync("rsa", { modulusLength: 3072 });
    const n = algorithm === "HS256" ? [20_000, 20_000] : [2000, 200];
    let token = jwt.sign(claims, pair.privateKey, { algorithm }), t = process.hrtime.bigint();
    const spent = (count) => { const now = process.hrtime.bigint(), each = Number(now - t) / count; t = now; if (round) numbers.push(Math.round(each)); };
    for (let i = 0; i < n[0]; i++) jwt.verify(token, pair.publicKey, { algorithms: [algorithm], audience: "shop", issuer: claims.iss });
    spent(n[0]);
    for (let i = 0; i < n[1]; i++) token = jwt.sign(claims, pair.privateKey, { algorithm });
    spent(n[1]);
  }
} else if (what === "mail") {
  const file = (size) => Buffer.from(Array.from({ length: size }, (_, i) => i % 251));
  const message = { from: '"Größe" <shop@example.com>', to: '"Ana" <ana@example.com>', subject: "Your order is on its way — 你好", text: "Olá\n\nIt is on its way.\n",
    html: "<p>你好, it is <b>on its way</b>.</p>", attachments: [{ filename: "a.bin", content: file(1000) }] };
  const large = { ...message, attachments: [{ filename: "b.bin", content: file(10_000_000) }] };
  const server = nodemailer.createTransport({ host: "127.0.0.1", port: Number(where), ignoreTLS: true, pool: true, maxConnections: 1, maxMessages: Infinity });
  let t = performance.now();
  for (let i = 0; i < 500; i++) await server.sendMail(message);
  numbers.push(Math.round(performance.now() - t));
  t = performance.now();
  await server.sendMail(large);
  numbers.push(Math.round(performance.now() - t));
  server.close();
} else if (what === "graphile-worker") {
  const utils = await makeWorkerUtils({ connectionString: where }), pool = new pg.Pool({ connectionString: where });
  await utils.migrate();
  for (const concurrency of [1, 4, 16]) {
    await pool.query("select graphile_worker.add_job('nothing', '\"hello\"') from generate_series(1, 4000)");
    let done = 0, end;
    const all = new Promise((resolve) => (end = resolve)), t = performance.now();
    const runner = await run({ connectionString: where, concurrency, maxPoolSize: 20, logger: new Logger(() => () => {}), taskList: { nothing: async () => { if (++done === 4000) end(); } } });
    await all;
    numbers.push(Math.round((4000 / (performance.now() - t)) * 1000));
    await runner.stop();
  }
  await pool.query("drop schema graphile_worker cascade");
  await utils.release();
  await pool.end();
} else {
  // What its documentation says for speed: `batchSize`.
  const pool = new pg.Pool({ connectionString: where }), b = new (boss.PgBoss ?? boss.default)(where);
  await b.start();
  await b.createQueue("nothing");
  for (const batchSize of [1, 100, 500]) {
    const count = batchSize === 1 ? 1000 : 20000;
    await b.insert("nothing", Array.from({ length: count }, () => ({ data: "hello" })));
    const t = performance.now();
    for (let done = 0; done < count; ) {
      const jobs = await b.fetch("nothing", { batchSize });
      await b.complete("nothing", jobs.map((job) => job.id));
      done += jobs.length;
    }
    numbers.push(Math.round((count / (performance.now() - t)) * 1000));
  }
  await b.stop({ graceful: false });
  await pool.query("drop schema pgboss cascade");
  await pool.end();
}
console.log(numbers.join(" "));
process.exit(0);
