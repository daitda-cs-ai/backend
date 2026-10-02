from db import connect, create_inquiry


def main():
    # 1. 터미널에서 문의 내용 입력받기
    content = input("문의 내용을 입력하세요: ").strip()

    if not content:
        print("문의 내용을 입력해 주세요.")
        return

    # 2. PostgreSQL 연결
    with connect() as conn:

        # 3. 기존 더미 고객 찾기
        customer = conn.execute(
            """
            SELECT id, name
            FROM cs_chatbot.customer
            WHERE email = %s
            ORDER BY id
            LIMIT 1
            """,
            ("demo@example.invalid",)
        ).fetchone()

        if customer is None:
            print("실습용 고객을 찾지 못했습니다.")
            return

        # 4. 이 고객의 새 대화방 생성
        conversation = conn.execute(
            """
            INSERT INTO cs_chatbot.conversation (
                customer_id,
                title
            )
            VALUES (%s, %s)
            RETURNING id
            """,
            (customer["id"], "문의 저장 실습")
        ).fetchone()

        # 5. 기존 db.py의 함수로 문의 저장
        inquiry_id = create_inquiry(
            conn=conn,
            customer_id=customer["id"],
            conversation_id=conversation["id"],
            content=content
        )

    # with 블록을 정상적으로 빠져나오면 저장이 확정됨
    print("\n문의 저장 완료!")
    print("고객:", customer["name"])
    print("대화방 번호:", conversation["id"])
    print("문의 번호(id):", inquiry_id)
    print("문의 내용:", content)


if __name__ == "__main__":
    main()