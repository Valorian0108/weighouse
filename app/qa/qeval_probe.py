import base64
import json
import urllib.request

PKG = b"gno.land/r/g14xvxs5ml67ggynte5rpysnq9q5cv976lrxfnlh/waag/bank/v1."
BOB = b'address("g1upy26dmn7hucg6vreclxzl74tcdp9wst85j78d")'


def q(expr):
    body = {
        "jsonrpc": "2.0",
        "id": 1,
        "method": "abci_query",
        "params": {
            "path": "vm/qeval",
            "data": base64.b64encode(PKG + expr).decode(),
            "height": "0",
            "prove": False,
        },
    }
    req = urllib.request.Request(
        "https://rpc.onyx.testnets.gno.land:443/",
        data=json.dumps(body).encode(),
        headers={"Content-Type": "application/json"},
    )
    d = json.load(urllib.request.urlopen(req))
    rb = d["result"]["response"]["ResponseBase"]
    if rb.get("Error"):
        return "ERR " + rb["Log"][:300]
    return base64.b64decode(rb["Data"]).decode().strip()


for e in [
    b"SaverSharesOf(" + BOB + b")",
    b"SaverBalanceMicro(" + BOB + b")",
    b"BalanceOf(" + BOB + b")",
    b"SeedSharesLocked()",
]:
    print(e.decode(), "=>", q(e))
