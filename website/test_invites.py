"""Integration checks for a running local Worker. Uses reserved test addresses."""
from http.client import HTTPConnection
import json

ORIGIN = "http://localhost:8791"


def check(expected, payload, origin=ORIGIN, method="POST"):
    conn = HTTPConnection("localhost", 8791, timeout=5)
    try:
        conn.request(method, "/api/invites", json.dumps(payload),
                     {"Origin": origin, "Content-Type": "application/json"})
        response = conn.getresponse()
        assert response.status == expected, (expected, response.status)
        assert not response.read()
    finally:
        conn.close()


if __name__ == "__main__":
    request = {"email": "qa@example.test", "device": "Mac"}
    check(405, None, method="GET")
    check(403, request, origin="https://example.test")
    check(413, {"email": "a" * 2049})
    check(400, None)
    check(400, dict(request, email="invalid"))
    check(400, dict(request, device="unknown"))
    check(204, request)
    check(204, dict(request, email="QA@example.test"))
    print("Invite endpoint checks passed")
