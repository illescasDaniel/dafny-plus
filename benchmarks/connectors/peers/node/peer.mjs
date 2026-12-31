// The work of src/Main.dfy with ioredis, mongodb and @aws-sdk/client-s3.
import { createReadStream, createWriteStream, statSync } from 'node:fs'
import { pipeline } from 'node:stream/promises'
const [part, address, id, secret, folder] = process.argv.slice(2)
let last
const start = () => { last = performance.now() }
const since = () => { console.log(Math.round(performance.now() - last)); start() }
const value = 'a value of some thirty characters', key = i => 'bench:' + i
const sixteen = f => Promise.all(Array.from({ length: 16 }, (_, i) => f(i)))

if (part === 'redis') {
  const { default: Redis } = await import('ioredis')
  const db = new Redis(address)
  const ask = async (first, count) => { for (let i = 0; i < count; i++) { await db.set(key((first + i) % 1000), value); if (await db.get(key((first + i) % 1000)) !== value) throw 0 } }
  start(); await ask(0, 5000); since()
  await sixteen(i => ask(i * 60, 2500)); since()
  const pipe = db.pipeline()
  for (let i = 0; i < 100_000; i++) pipe.set(key(i % 1000), value)
  await pipe.exec(); since()
  await db.del(...Array.from({ length: 1000 }, (_, i) => key(i)))
  db.disconnect()
} else if (part === 'mongo') {
  const { MongoClient } = await import('mongodb')
  const client = await new MongoClient(address).connect(), rows = client.db().collection('bench')
  await rows.deleteMany({})
  const made = Array.from({ length: 100_000 }, (_, i) => ({ _id: i, name: 'number ' + i, year: 1900 + i % 100, tags: ['a', 'some tag'] }))
  start(); await rows.insertMany(made); since()
  if ((await rows.find().toArray()).length !== 100_000) throw 0
  since()
  for (let i = 0; i < 5000; i++) if (!await rows.findOne({ _id: i * 19 })) throw 0
  since(); await rows.deleteMany({}); await client.close()
} else {
  const { S3Client, PutObjectCommand, GetObjectCommand } = await import('@aws-sdk/client-s3')
  const s3 = new S3Client({ endpoint: address, region: 'us-east-1', forcePathStyle: true, credentials: { accessKeyId: id, secretAccessKey: secret } })
  const small = Buffer.from(Array.from({ length: 10_000 }, (_, i) => i % 251))
  const ask = async (first, count) => {
    for (let i = 0; i < count; i++) {
      await s3.send(new PutObjectCommand({ Bucket: 'bench', Key: key(first + i), Body: small }))
      if ((await (await s3.send(new GetObjectCommand({ Bucket: 'bench', Key: key(first + i) }))).Body.transformToByteArray()).length !== 10_000) throw 0
    }
  }
  start(); await ask(0, 300); since()
  await sixteen(i => ask(i * 100, 100)); since()
  await s3.send(new PutObjectCommand({ Bucket: 'bench', Key: 'large', Body: createReadStream(folder + '/large'), ContentLength: statSync(folder + '/large').size })); since()
  await pipeline((await s3.send(new GetObjectCommand({ Bucket: 'bench', Key: 'large' }))).Body, createWriteStream(folder + '/back')); since()
}
