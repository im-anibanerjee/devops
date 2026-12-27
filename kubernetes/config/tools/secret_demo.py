# real python, made-up values only (none of these is a real credential).
import base64, json
from kubernetes import client
from cryptography.fernet import Fernet

print("1. base64 is a reversible re-spelling, no key involved")
for text in ["testpw-not-real", "admin"]:
    enc = base64.b64encode(text.encode()).decode()
    print(f"   {text!r:20} -> {enc!r:26} -> back: {base64.b64decode(enc).decode()!r}")
print("   the kubernetes.io docs example value, decoded with no key at all:")
print("   ", base64.b64decode("UyFCXCpkJHpEc2I9"), base64.b64decode("YWRtaW4="))

print("\n2. the trailing newline trap (echo adds one, echo -n does not)")
print("   echo  'testpw-not-real'    ->", base64.b64encode(b"testpw-not-real\n").decode())
print("   echo -n 'testpw-not-real'  ->", base64.b64encode(b"testpw-not-real").decode())

print("\n3. stringData against data: the API server turns stringData into base64 data")
string_data = {"POSTGRES_PASSWORD": "testpw-not-real"}
secret = client.V1Secret(api_version="v1", kind="Secret", metadata=client.V1ObjectMeta(name="accounts-db-credentials", namespace="accounts-dev"),
                         type="Opaque", data={k: base64.b64encode(v.encode()).decode() for k, v in string_data.items()})
print(json.dumps(client.ApiClient().sanitize_for_serialization(secret), indent=2))

print("\n4. real encryption is different: it needs a key, and without the key the text is useless")
key = Fernet.generate_key()
token = Fernet(key).encrypt(b"testpw-not-real")
print("   ciphertext (first 40 chars):", token.decode()[:40] + "...")
try:
    Fernet(Fernet.generate_key()).decrypt(token)
except Exception as e:
    print("   decrypt with the wrong key ->", type(e).__name__)
print("   decrypt with the right key ->", Fernet(key).decrypt(token).decode())
