"""고객 상황 — AI 서버에 넘기는 '고른 주문'의 상태 (docs/AI_SERVER_CONTRACT.md의 context).

AI 서버는 DB에 직접 접속하지 않으므로(설계 결정 D4) 백엔드가 주문·결제·배송·반품 상태를 모아 보냅니다.
AI 서버는 이 값으로 ① 상황 규칙(예: 상품 준비 중 취소 요청 → 담당자, 반품 거절 → 담당자)을 판단하고
② 답변에 고객의 실제 상태를 대입합니다(S3).

형식은 ai-server data/csv/scenario_eval.csv의 context_json과 같습니다 (평가와 서비스가 같은 입력을 쓰도록).
날짜는 '오늘 기준 며칠'로 바꿔서 보냅니다 (AI가 날짜 계산을 틀리지 않게, 반품 기한 7일 판단 등).
값이 없는 항목은 넣지 않습니다. 주문을 고르지 않은 채팅은 {} (AI가 어떤 주문인지 되묻게 됨).
"""
from datetime import datetime

from app.models import Order, utcnow
from app.plugins.order_source import product_name


def _days(since: datetime | None, now: datetime) -> int | None:
    return None if since is None else max(0, (now - since).days)


def order_context(order: Order | None, now: datetime | None = None) -> dict:
    if order is None:
        return {}
    now = now or utcnow()
    ctx: dict = {"order_no": order.order_no, "product_name": product_name(order),
                 "order_status": order.status, "total_amount": order.total_amount}
    if order.status == "PENDING":
        ctx["hours_since_order"] = int((now - order.order_date).total_seconds() // 3600)

    if (p := order.payment) is not None:
        ctx["payment_method"] = p.payment_method
        ctx["payment_status"] = p.payment_status

    if (s := order.shipping) is not None:
        ctx.update(shipping_method=s.shipping_method, shipping_status=s.status,
                   carrier_name=s.carrier_name, tracking_number=s.tracking_number)
        if s.estimated_delivery_date and s.status not in ("DELIVERED", "CANCELED"):
            ctx["estimated_delivery_in_days"] = (s.estimated_delivery_date - now.date()).days
        if s.delivered_at is not None:
            ctx["days_since_delivered"] = _days(s.delivered_at, now)

    if (r := order.refund) is not None:
        ctx.update(refund_status=r.refund_status, refund_reason=r.refund_reason, refund_amount=r.refund_amount)
        if r.refund_status == "COMPLETED":
            ctx["days_since_refund_completed"] = _days(r.processed_at, now)
        else:
            ctx["days_since_refund_requested"] = _days(r.requested_at, now)

    if order.status == "CANCELED":
        # 팀 DB에 취소 시각 칸이 없어서, 취소될 때 함께 바뀌는 결제(취소·환불) 갱신 시각을 씀
        canceled_at = order.payment.updated_at if order.payment is not None else order.updated_at
        ctx["days_since_canceled"] = _days(canceled_at, now)

    return {k: v for k, v in ctx.items() if v is not None}
