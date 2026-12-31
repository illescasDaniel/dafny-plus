"""The work of src/Main.dfy with redis-py, PyMongo and boto3."""
import sys, time
from concurrent.futures import ThreadPoolExecutor

last = 0
def start():
    global last; last = time.perf_counter()
def since():
    print(int((time.perf_counter() - last) * 1000)); start()

part, address = sys.argv[1], sys.argv[2]
value = "a value of some thirty characters"
key = lambda i: f"bench:{i}"

if part == "redis":
    import redis
    db = redis.Redis.from_url(address, decode_responses=True)
    def ask(first, count):
        for i in range(count):
            db.set(key((first + i) % 1000), value); assert db.get(key((first + i) % 1000)) == value
    start(); ask(0, 5000); since()
    with ThreadPoolExecutor(16) as pool: list(pool.map(lambda i: ask(i * 60, 2500), range(16)))
    since()
    pipe = db.pipeline(transaction=False)
    for i in range(100_000): pipe.set(key(i % 1000), value)
    pipe.execute(); since()
    db.delete(*map(key, range(1000)))
elif part == "mongo":
    import pymongo
    rows = pymongo.MongoClient(address).get_default_database()["bench"]
    rows.delete_many({})
    made = [{"_id": i, "name": f"number {i}", "year": 1900 + i % 100, "tags": ["a", "some tag"]} for i in range(100_000)]
    start(); rows.insert_many(made); since()
    assert len(list(rows.find())) == 100_000; since()
    for i in range(5000): assert rows.find_one({"_id": i * 19})
    since(); rows.delete_many({})
else:
    import boto3
    from botocore.config import Config
    s3 = boto3.client("s3", endpoint_url=address, aws_access_key_id=sys.argv[3], aws_secret_access_key=sys.argv[4], region_name="us-east-1", config=Config(max_pool_connections=16, s3={"addressing_style": "path"}))
    small = bytes(i % 251 for i in range(10_000))
    def ask(first, count):
        for i in range(count):
            s3.put_object(Bucket="bench", Key=key(first + i), Body=small); assert len(s3.get_object(Bucket="bench", Key=key(first + i))["Body"].read()) == 10_000
    start(); ask(0, 300); since()
    with ThreadPoolExecutor(16) as pool: list(pool.map(lambda i: ask(i * 100, 100), range(16)))
    since()
    s3.upload_file(sys.argv[5] + "/large", "bench", "large"); since()
    s3.download_file("bench", "large", sys.argv[5] + "/back"); since()
