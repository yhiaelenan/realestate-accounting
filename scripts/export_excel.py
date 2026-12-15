"""
تصدير كل بيانات البرنامج لملف Excel واحد (شيت لكل جدول).
بيشتغل كل يوم من GitHub Actions، وبيبعت الملف على الإيميل.
الملف بيتفتح في Excel و Numbers و Google Sheets.

المتغيرات المطلوبة:
  SUPABASE_DB_URL      رابط قاعدة البيانات (Session pooler)
  GMAIL_USER           الإيميل اللي هيبعت (اختياري)
  GMAIL_APP_PASSWORD   App Password بتاع الإيميل ده (اختياري)
  REPORT_TO            الإيميلات اللي هتستلم، مفصولة بفاصلة (اختياري)
لو متغيرات الإيميل مش موجودة، الملف بيتحفظ بس ويترفع على GitHub.
"""
import json
import os
import smtplib
import sys
import uuid
from datetime import date, datetime
from email.message import EmailMessage
from zoneinfo import ZoneInfo

import psycopg
from openpyxl import Workbook
from openpyxl.styles import Alignment, Font, PatternFill

CAIRO = ZoneInfo("Africa/Cairo")

# أسماء الشيتات بالعربي، والجداول اللي مش هنا بتطلع باسمها الإنجليزي
SHEET_NAMES = {
    "projects": "المشاريع",
    "units": "الوحدات",
    "customers": "العملاء",
    "contracts": "العقود",
    "installments": "الأقساط",
    "payments": "التحصيلات",
    "accounts": "الخزن والبنوك",
    "transactions": "حركات الخزنة",
    "contractors": "المقاولين",
    "contractor_contracts": "عقود المقاولين",
    "progress_claims": "المستخلصات",
    "profiles": "المستخدمين",
    "audit_log": "سجل التعديلات",
}
ORDER = list(SHEET_NAMES)
SKIP = {"app_releases"}
STATUS_AR = {"pending": "قيد المراجعة", "approved": "معتمد", "rejected": "مرفوض"}


def cell_value(v):
    if v is None:
        return None
    if isinstance(v, datetime):
        if v.tzinfo:
            v = v.astimezone(CAIRO).replace(tzinfo=None)
        return v
    if isinstance(v, (date, int, float)):
        return v
    if isinstance(v, uuid.UUID):
        return str(v)
    if isinstance(v, (dict, list)):
        return json.dumps(v, ensure_ascii=False, default=str)
    try:  # Decimal
        from decimal import Decimal
        if isinstance(v, Decimal):
            return v
    except ImportError:
        pass
    s = str(v)
    return STATUS_AR.get(s, s)


def build(db_url: str, path: str) -> dict:
    wb = Workbook()
    wb.remove(wb.active)
    counts = {}
    header_fill = PatternFill("solid", fgColor="0F766E")
    with psycopg.connect(db_url) as conn, conn.cursor() as cur:
        cur.execute(
            "select table_name from information_schema.tables "
            "where table_schema = 'public' and table_type = 'BASE TABLE'"
        )
        tables = [r[0] for r in cur.fetchall() if r[0] not in SKIP]
        tables.sort(key=lambda t: (ORDER.index(t) if t in ORDER else 99, t))
        for t in tables:
            cur.execute(
                "select 1 from information_schema.columns where table_schema = 'public' "
                "and table_name = %s and column_name = 'cancelled_at'", (t,))
            # الحركات اللي اتلغى اعتمادها (اتعملها استرجاع) مبتطلعش في الملف
            where = " where cancelled_at is null" if cur.fetchone() else ""
            cur.execute(f'select * from public."{t}"{where} order by 1')
            cols = [d.name for d in cur.description]
            rows = cur.fetchall()
            ws = wb.create_sheet(SHEET_NAMES.get(t, t)[:31])
            ws.sheet_view.rightToLeft = True
            ws.append(cols)
            for c in ws[1]:
                c.font = Font(bold=True, color="FFFFFF")
                c.fill = header_fill
                c.alignment = Alignment(horizontal="center")
            for r in rows:
                ws.append([cell_value(v) for v in r])
            for i, col in enumerate(cols, start=1):
                width = max([len(col)] + [len(str(ws.cell(row=j, column=i).value or ""))
                                           for j in range(2, min(ws.max_row, 200) + 1)])
                ws.column_dimensions[ws.cell(row=1, column=i).column_letter].width = min(max(width + 2, 10), 45)
            ws.freeze_panes = "A2"
            counts[t] = len(rows)
    wb.save(path)
    return counts


def send(path: str, counts: dict):
    user = os.environ.get("GMAIL_USER")
    password = os.environ.get("GMAIL_APP_PASSWORD")
    to = os.environ.get("REPORT_TO")
    if not (user and password and to):
        print("Email secrets not set; skipping email.")
        return
    today = datetime.now(CAIRO).strftime("%Y-%m-%d")
    msg = EmailMessage()
    msg["Subject"] = f"نسخة Excel من بيانات الحسابات — {today}"
    msg["From"] = user
    msg["To"] = to
    lines = "\n".join(f"- {SHEET_NAMES.get(t, t)}: {n} صف" for t, n in counts.items())
    msg.set_content(f"دي نسخة اليوم من كل بيانات البرنامج.\n\n{lines}\n\nالملف بيتفتح في Excel أو Numbers.")
    with open(path, "rb") as f:
        msg.add_attachment(
            f.read(),
            maintype="application",
            subtype="vnd.openxmlformats-officedocument.spreadsheetml.sheet",
            filename=os.path.basename(path),
        )
    with smtplib.SMTP_SSL("smtp.gmail.com", 465) as s:
        s.login(user, password)
        s.send_message(msg)
    print(f"Sent to {to}")


if __name__ == "__main__":
    db = os.environ.get("SUPABASE_DB_URL") or (sys.argv[1] if len(sys.argv) > 1 else None)
    if not db:
        sys.exit("SUPABASE_DB_URL is missing")
    day = datetime.now(CAIRO).strftime("%Y-%m-%d")
    out = os.path.join(os.environ.get("OUT_DIR", "."), f"real-estate-data-{day}.xlsx")
    counts = build(db, out)
    print(out, counts)
    send(out, counts)
