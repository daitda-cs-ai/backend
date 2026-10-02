"""빈 PostgreSQL 데이터베이스에 신규 cs_chatbot 스키마를 생성합니다."""
import argparse
from pathlib import Path
from db import connect


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--demo', action='store_true', help='가상 샘플 데이터도 적재')
    parser.add_argument('--extra-demo', action='store_true', help='기본 샘플과 확장 더미데이터 적재')
    parser.add_argument('--add-extra-demo', action='store_true', help='이미 생성한 샘플 DB에 확장 더미데이터만 추가')
    args = parser.parse_args()
    if args.add_extra_demo and (args.demo or args.extra_demo):
        parser.error('--add-extra-demo는 다른 샘플 옵션과 함께 사용하지 않습니다.')
    base = Path(__file__).resolve().parent
    # SQL 자체에 BEGIN/COMMIT이 있으므로 autocommit 연결에서 실행합니다.
    with connect() as conn:
        conn.autocommit = True
        exists = conn.execute("SELECT 1 FROM pg_namespace WHERE nspname='cs_chatbot'").fetchone()
        if args.add_extra_demo:
            if not exists:
                parser.error('스키마가 없습니다. 먼저 --extra-demo로 생성하세요.')
            try:
                conn.execute((base/'seed_extra.sql').read_text(encoding='utf-8'))
            except Exception:
                conn.execute('ROLLBACK')
                raise
            print('확장 더미데이터 추가 완료')
            return
        if exists:
            parser.error('cs_chatbot 스키마가 이미 있습니다. 새 연습용 DB를 사용하세요. 기존 데이터는 삭제하지 않습니다.')
        try:
            conn.execute((base/'schema.sql').read_text(encoding='utf-8'))
            if args.demo or args.extra_demo:
                conn.execute((base/'seed_demo.sql').read_text(encoding='utf-8'))
            if args.extra_demo:
                conn.execute((base/'seed_extra.sql').read_text(encoding='utf-8'))
        except Exception:
            conn.execute('ROLLBACK')
            raise
    print('PostgreSQL 초기화 완료' + (' (확장 가상 샘플 포함)' if args.extra_demo else ' (기본 가상 샘플 포함)' if args.demo else ''))


if __name__ == '__main__':
    main()
