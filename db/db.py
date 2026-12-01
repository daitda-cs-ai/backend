"""PostgreSQL / psycopg 3. customer_id는 반드시 인증된 서버 세션에서 전달하세요."""
import os
from pathlib import Path
from uuid import uuid4

import psycopg
from psycopg.rows import dict_row
from dotenv import load_dotenv

load_dotenv(Path(__file__).with_name('.env'))


def connect():
    required = ('PGHOST', 'PGDATABASE', 'PGUSER', 'PGPASSWORD')
    missing = [key for key in required if not os.getenv(key)]
    if missing:
        raise RuntimeError('DB 환경변수 누락: ' + ', '.join(missing))
    return psycopg.connect(
        host=os.environ['PGHOST'], port=int(os.getenv('PGPORT', '5432')),
        dbname=os.environ['PGDATABASE'], user=os.environ['PGUSER'],
        password=os.environ['PGPASSWORD'], sslmode=os.getenv('PGSSLMODE', 'prefer'),
        connect_timeout=10, row_factory=dict_row,
        options='-c search_path=cs_chatbot,public -c timezone=UTC',
    )


def get_order(conn, customer_id, order_no):
    return conn.execute('''
        SELECT o.order_no,o.status AS order_status,o.total_amount,
               s.status AS shipping_status,s.carrier_name,s.tracking_number,
               s.estimated_delivery_date
        FROM cs_chatbot.orders o LEFT JOIN cs_chatbot.shipping s ON s.order_id=o.id
        WHERE o.customer_id=%s AND o.order_no=%s
    ''', (customer_id, order_no)).fetchone()


def get_chat_history(conn, customer_id, conversation_id):
    return conn.execute('''
        SELECT role,content,occurred_at,inquiry_id FROM cs_chatbot.chat_history
        WHERE customer_id=%s AND conversation_id=%s
        ORDER BY occurred_at,inquiry_id,event_order,event_id
    ''', (customer_id, conversation_id)).fetchall()


def create_inquiry(conn, customer_id, conversation_id, content, order_id=None):
    if not content.strip():
        raise ValueError('문의 내용이 비어 있습니다.')
    return conn.execute('''
        INSERT INTO cs_chatbot.inquiry(inquiry_no,conversation_id,customer_id,order_id,content)
        VALUES (%s,%s,%s,%s,%s) RETURNING id
    ''', ('INQ-' + uuid4().hex, conversation_id, customer_id, order_id, content)).fetchone()['id']


def approve_and_send(conn, response_id, admin_id, final_text,
                     category=None, intent=None, urgency=None,
                     use_for_training=False, remark=None):
    """호출자는 인증된 관리자 ID를 전달. 바깥 with connect()가 commit/rollback 담당."""
    if not final_text.strip():
        raise ValueError('최종 답변은 비어 있을 수 없습니다.')
    r = conn.execute('''
        SELECT r.*,a.category,a.intent,a.urgency FROM cs_chatbot.ai_response r
        JOIN cs_chatbot.ai_analysis a ON a.id=r.analysis_id
        WHERE r.id=%s FOR UPDATE OF r
    ''', (response_id,)).fetchone()
    if r is None or r['status'] == 'SENT':
        raise ValueError('검토 가능한 미전송 답변이 없습니다.')
    conn.execute('''
        INSERT INTO cs_chatbot.admin_review(
            response_id,admin_id,original_category,modified_category,
            original_intent,modified_intent,original_urgency,modified_urgency,
            original_response,modified_response,approved,use_for_training,remark)
        VALUES (%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,TRUE,%s,%s)
    ''', (response_id,admin_id,r['category'],category or r['category'],
          r['intent'],intent or r['intent'],r['urgency'],urgency or r['urgency'],
          r['response_text'],final_text,use_for_training,remark))
    conn.execute('''
        UPDATE cs_chatbot.ai_response SET final_response_text=%s,status='SENT',
            sent_at=clock_timestamp(),sent_automatically=FALSE
        WHERE id=%s
    ''', (final_text,response_id))


if __name__ == '__main__':
    with connect() as conn:
        print(conn.execute('SELECT current_database() AS database,version() AS version').fetchone())
        customer = conn.execute("SELECT id FROM cs_chatbot.customer WHERE email='demo@example.invalid'").fetchone()
        if customer:
            print(get_order(conn, customer['id'], 'DEMO-ORDER-001'))
            conv = conn.execute('SELECT id FROM cs_chatbot.conversation WHERE customer_id=%s ORDER BY id LIMIT 1', (customer['id'],)).fetchone()
            if conv:
                print(get_chat_history(conn, customer['id'], conv['id']))
