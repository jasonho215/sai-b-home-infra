"""Point a checkout of cloudflare/agentic-inbox at the cowzaap role mailboxes."""

import pathlib
import sys

path = pathlib.Path(sys.argv[1])
text = path.read_text()
text = text.replace('"DOMAINS": "example.com"', '"DOMAINS": "cowzaap.dev"')
old = '"EMAIL_ADDRESSES": []'
new = """"EMAIL_ADDRESSES": [
			"hermes-dev@cowzaap.dev",
			"hermes-product-owner@cowzaap.dev",
			"hermes-qa@cowzaap.dev",
			"hermes-tech-lead@cowzaap.dev"
		]"""
if old not in text:
    raise SystemExit("wrangler.jsonc no longer has an empty EMAIL_ADDRESSES list")
path.write_text(text.replace(old, new, 1))
