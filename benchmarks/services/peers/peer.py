"""The same as src/Services.dfy: tokens with PyJWT, mail with smtplib."""
import smtplib, sys, time
from email.message import EmailMessage
from email.utils import formatdate, make_msgid

if sys.argv[1] == "tokens":
    import jwt
    from cryptography.hazmat.primitives.asymmetric import ec, rsa
    claims, secret = {"sub": "user-12345", "exp": 2_000_000_000, "iss": "https://accounts.example.com", "aud": "shop", "iat": 1_700_000_000}, b"x" * 32
    for algorithm, key, checks, signs in [("HS256", secret, 20_000, 20_000), ("ES256", ec.generate_private_key(ec.SECP256R1()), 2000, 200), ("RS256", rsa.generate_private_key(65537, 3072), 2000, 200)]:
        token, public = jwt.encode(claims, key, algorithm), key if key is secret else key.public_key()
        t0 = time.perf_counter()
        for _ in range(checks): jwt.decode(token, public, algorithms=[algorithm], audience="shop", issuer=claims["iss"])
        t1 = time.perf_counter()
        for _ in range(signs): jwt.encode(claims, key, algorithm)
        print(round((t1 - t0) / checks * 1e9), round((time.perf_counter() - t1) / signs * 1e9), end=" ")
else:
    def message(size):
        m = EmailMessage()
        m["From"], m["To"], m["Subject"] = "Größe <shop@example.com>", "Ana <ana@example.com>", "Your order is on its way — 你好"
        m["Date"], m["Message-ID"] = formatdate(), make_msgid(domain="example.com")
        m.set_content("Olá\n\nIt is on its way.\n")
        m.add_alternative("<p>你好, it is <b>on its way</b>.</p>", subtype="html")
        m.add_attachment(file[size], maintype="application", subtype="octet-stream", filename="a.bin")
        return m
    file = {size: bytes(i % 251 for i in range(size)) for size in (1000, 10_000_000)}
    server = smtplib.SMTP("127.0.0.1", int(sys.argv[2]))
    t0 = time.perf_counter()
    for _ in range(500): server.send_message(message(1000))
    t1 = time.perf_counter()
    server.send_message(message(10_000_000))
    print(round((t1 - t0) * 1000), round((time.perf_counter() - t1) * 1000))
    server.quit()
