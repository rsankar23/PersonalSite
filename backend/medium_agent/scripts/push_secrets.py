#!/usr/bin/env python3
"""Merge optional credentials from .env into the stack's secret and print the API URL.

    python scripts/push_secrets.py [--print-key]
"""
import argparse
import json
import os
import sys

import boto3

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _env import load_env  # noqa: E402

load_env()


def stack_outputs(region: str, name: str) -> dict:
    stack = boto3.client("cloudformation", region_name=region).describe_stacks(StackName=name)["Stacks"][0]
    return {o["OutputKey"]: o["OutputValue"] for o in stack.get("Outputs", [])}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--print-key", action="store_true", help="print the generated API key (treat as a secret)")
    args = ap.parse_args()
    region = os.environ.get("AWS_REGION", "us-west-2")
    out = stack_outputs(region, os.environ.get("STACK_NAME", "medium-agent"))

    sm = boto3.client("secretsmanager", region_name=region)
    secret = json.loads(sm.get_secret_value(SecretId=out["SecretArn"])["SecretString"] or "{}")
    if os.environ.get("MEDIUM_TOKEN"):
        secret["medium_token"] = os.environ["MEDIUM_TOKEN"]
        sm.put_secret_value(SecretId=out["SecretArn"], SecretString=json.dumps(secret))
        print("Stored medium_token.")

    print(f"API URL:    {out['ApiUrl']}")
    print(f"Secret ARN: {out['SecretArn']}")
    print("API key:    " + (secret["api_key"] if args.print_key else "(run with --print-key to reveal)"))
    print("LinkedIn:   " + ("connected" if secret.get("linkedin_access_token")
                            else "not connected: run python scripts/linkedin_auth.py"))


if __name__ == "__main__":
    main()
