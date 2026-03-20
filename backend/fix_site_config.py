"""
Diagnostic script: check and fix site_config selectors in the database.
Usage: python fix_site_config.py
"""
import json
import sqlite3
import sys

DB_PATH = "/data/workspace/lesson-plan/db/lessonplan.db"

# The correct selectors config for pointhouse course 221
CORRECT_SELECTORS = {
    "_platform": "pointhouse",
    "_api_base": "https://www.pointhouse.cn",
    "_login": {
        "url": "https://www.pointhouse.cn/login",
        "username": "15688888888",
        "password": "njup!6500",
        "wait_after": 4
    }
}


def main():
    conn = sqlite3.connect(DB_PATH)
    conn.row_factory = sqlite3.Row
    cur = conn.cursor()

    # Check all site_configs
    cur.execute("SELECT id, name, base_url, selectors, is_active FROM site_configs")
    rows = cur.fetchall()

    if not rows:
        print("=== No site_configs found in database ===")
        print("Creating a new site_config for pointhouse course 221...")
        cur.execute(
            "INSERT INTO site_configs (name, base_url, selectors, is_active, created_by, created_at) "
            "VALUES (?, ?, ?, ?, ?, datetime('now'))",
            (
                "Pointhouse Course 221",
                "https://www.pointhouse.cn/courses/221",
                json.dumps(CORRECT_SELECTORS, ensure_ascii=False),
                1,
                1,  # admin user id
            ),
        )
        conn.commit()
        print(f"Created site_config id={cur.lastrowid}")
    else:
        print(f"=== Found {len(rows)} site_config(s) ===\n")
        for row in rows:
            row_id = row["id"]
            name = row["name"]
            base_url = row["base_url"]
            selectors_raw = row["selectors"]
            is_active = row["is_active"]

            print(f"ID: {row_id}")
            print(f"  Name: {name}")
            print(f"  URL: {base_url}")
            print(f"  Active: {is_active}")

            # Parse selectors
            if selectors_raw:
                try:
                    selectors = json.loads(selectors_raw) if isinstance(selectors_raw, str) else selectors_raw
                except json.JSONDecodeError:
                    selectors = {}
            else:
                selectors = {}

            print(f"  Selectors: {json.dumps(selectors, ensure_ascii=False, indent=4)}")

            # Check if selectors need fixing
            if not selectors or not selectors.get("_platform"):
                print(f"\n  ⚠️  selectors is EMPTY or missing _platform!")
                print(f"  → This config will use Playwright mode (no API login)")
                print(f"  → Fixing: setting correct pointhouse selectors...")

                cur.execute(
                    "UPDATE site_configs SET selectors = ? WHERE id = ?",
                    (json.dumps(CORRECT_SELECTORS, ensure_ascii=False), row_id),
                )
                conn.commit()
                print(f"  ✅ Fixed! selectors updated for id={row_id}")
            else:
                platform = selectors.get("_platform")
                login = selectors.get("_login", {})
                print(f"  Platform: {platform}")
                print(f"  Login user: {login.get('username', 'N/A')}")
                if platform == "pointhouse" and login.get("username"):
                    print(f"  ✅ Config looks correct")
                else:
                    print(f"  ⚠️  Config may need attention")

            print()

    conn.close()
    print("Done.")


if __name__ == "__main__":
    main()
