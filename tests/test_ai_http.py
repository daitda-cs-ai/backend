"""AI 서버 연결 (AI_MODE=http) 테스트 — 실제 AI 서버 대신 HTTP 응답을 흉내 냄 (GPU·모델 없이 실행).

- v1 (기본): POST /v1/answer — 고객 상황(context)을 보내고, AI 서버의 자동답변 판단(route)을 따름
- chat (옛 형식): 팀 AI 서버(ddongzz/cs_chatbot) /chat {"query", "user_id"} → {"answer", "referenced_context", "processing_time"}
"""
from datetime import date, timedelta

import httpx
import pytest

from app.config import Settings
from app.enums import ReviewReason
from app.models import Order, OrderItem, Payment, Refund, Shipping, utcnow
from app.plugins import http_ai
from app.plugins.ai_client import AIRequest, AIResult
from app.plugins.http_ai import NO_INFO_CONFIDENCE, HttpAIClient, from_chat_response
from app.services.customer_context import order_context
from app.services.decision import decide

AUTO_Q = "배송 기간이 며칠이나 걸리나요?"      # 키워드 2개 → 0.95
CONTEXT = "배송은 결제 완료 후 1~3일 안에 출고됩니다.\n\n도서산간 지역은 2~3일이 더 걸릴 수 있습니다."
NO_INFO = "제공된 약관에서 해당 내용을 찾을 수 없어 정확한 안내가 어렵습니다."


class FakeAIServer:
    """httpx.post를 대신해 AI 서버처럼 응답하고, 받은 요청을 기록."""

    def __init__(self, answer: str, fmt: str = "chat", **extra):
        if fmt == "chat":
            self.body = {"answer": answer, "referenced_context": CONTEXT, "processing_time": 1.2, **extra}
        else:   # v1: AI 서버가 분류·판단까지 줌
            self.body = {"category": "배송", "intent": "배송 기간 확인", "category_confidence": 0.99,
                         "intent_confidence": 0.98, "answer": answer, "sources": [], "route": "ANSWER", **extra}
        self.calls: list[tuple[str, dict]] = []

    def post(self, url, json=None, timeout=None):
        self.calls.append((url, json))
        return httpx.Response(200, json=self.body, request=httpx.Request("POST", url))


@pytest.fixture
def fake_server(monkeypatch):
    def use(answer: str, fmt: str = "chat", **extra) -> FakeAIServer:
        server = FakeAIServer(answer, fmt, **extra)
        monkeypatch.setattr(http_ai.httpx, "post", server.post)
        monkeypatch.setattr("app.services.pipeline.get_ai_client", lambda: client_with(fmt))
        return server
    return use


def client_with(fmt: str) -> HttpAIClient:
    c = HttpAIClient()
    c.format = fmt
    return c


def test_chat_response_fills_classification_from_question():
    r = from_chat_response({"answer": "1~3일 걸립니다.", "referenced_context": CONTEXT}, AUTO_Q)
    assert (r.category, r.intent) == ("배송", "배송 기간 확인")
    assert r.category_confidence == r.intent_confidence == 0.95
    assert r.answer == "1~3일 걸립니다." and r.sources[0].text == CONTEXT


def test_chat_response_prefers_ai_server_values():
    r = from_chat_response({"answer": "네.", "category": "환불", "intent": "환불받기",
                            "category_confidence": 0.6, "intent_confidence": 0.7}, AUTO_Q)
    assert (r.category, r.intent, r.category_confidence, r.intent_confidence) == ("환불", "환불받기", 0.6, 0.7)


def test_no_info_answer_lowers_confidence():
    r = from_chat_response({"answer": NO_INFO, "referenced_context": ""}, AUTO_Q)
    assert r.category_confidence == r.intent_confidence == NO_INFO_CONFIDENCE and r.sources == []


def test_client_calls_chat_endpoint(fake_server):
    server = fake_server("1~3일 걸립니다.")
    client_with("chat").answer(AIRequest(inquiry_no="Q20261006-001", question=AUTO_Q))
    url, body = server.calls[0]
    assert url.endswith("/chat") and body == {"query": AUTO_Q, "user_id": "Q20261006-001"}


def test_chat_flow_auto_answer_and_review(client, customer_headers, admin_headers, fake_server):
    fake_server("배송은 결제 완료 후 1~3일 안에 출고됩니다.")
    d = client.post("/api/conversations", params={"wait": True}, json={"content": AUTO_Q}, headers=customer_headers).json()
    assert [m["role"] for m in d["messages"]] == ["CUSTOMER", "BOT"]
    assert d["messages"][1]["content"] == "배송은 결제 완료 후 1~3일 안에 출고됩니다."     # AI 서버 답변 그대로 전송

    fake_server(NO_INFO)                                                                # AI가 답을 못 찾음 → 검토
    r = client.post(f"/api/conversations/{d['inquiry_no']}/messages", params={"wait": True},
                    json={"content": AUTO_Q}, headers=customer_headers)
    assert r.json()["review_pending"] is True
    rq = client.get(f"/api/admin/reviews/{d['inquiry_no']}", headers=admin_headers).json()["review_question"]
    assert rq["ai_draft"]["text"] == NO_INFO and "/chat" in rq["analysis"]["analysis_model"]
    assert [x["code"] for x in rq["analysis"]["reasons"]] == ["LOW_CONFIDENCE"]


# ───────── v1: AI 서버의 자동답변 판단 (2026-12 S2 s2-04) ─────────

def test_v1_is_default_and_sends_context(fake_server):
    assert Settings(_env_file=None).ai_server_format == "v1"
    server = fake_server("내일 도착 예정이에요.", fmt="v1")
    ctx = {"order_no": "PERSONA-B-01", "order_status": "PREPARING"}
    r = HttpAIClient().answer(AIRequest(inquiry_no="Q1", question="언제 와요?", context=ctx))
    url, body = server.calls[0]
    assert url.endswith("/v1/answer") and body["context"] == ctx and body["history"] == []
    assert r.route == "ANSWER"


def _v1(**kw) -> AIResult:
    base = {"category": "주문", "intent": "주문 취소", "category_confidence": 0.99, "intent_confidence": 0.99,
            "answer": "취소 요청을 접수했어요.", "route": "ANSWER"}
    return AIResult(**(base | kw))


def test_v1_route_is_followed():
    s = Settings(_env_file=None)
    assert decide(_v1(), None, s).auto_send
    # AI 서버가 검토로 판단하면 신뢰도가 높아도 검토, 이유 코드는 그대로 (모르는 코드는 'AI 서버가 검토로 판단')
    d = decide(_v1(route="REVIEW", review_reasons=["R1", "NO_POLICY_BASIS", "SOMETHING_NEW"]), None, s)
    assert not d.auto_send and d.reasons == [ReviewReason.RULE_R1, ReviewReason.NO_POLICY_BASIS, ReviewReason.AI_REVIEW]
    assert decide(_v1(route="REVIEW"), None, s).reasons == [ReviewReason.AI_REVIEW]
    # 답변에 정책에 없는 표현(학습 데이터 오염 문구)이 있으면 AI 서버가 이유를 덧붙임 (ai-server 2026-12-17)
    d = decide(_v1(route="REVIEW", review_reasons=["LOW_CONFIDENCE", "OFF_POLICY_PHRASE"]), None, s)
    assert d.reasons == [ReviewReason.LOW_CONFIDENCE, ReviewReason.OFF_POLICY_PHRASE]
    # 정해진 안내문은 신뢰도가 낮아도 자동 전송 (분류와 상관없는 답이라서)
    assert decide(_v1(route="OUT_OF_SCOPE", category_confidence=0.3, intent_confidence=0.2), None, s).auto_send
    assert decide(_v1(route="CONTENTLESS", category_confidence=0.3, intent_confidence=0.2), None, s).auto_send
    # 백엔드의 안전 검사는 판단과 관계없이 적용
    assert decide(_v1(answer=""), None, s).reasons == [ReviewReason.EMPTY_ANSWER]
    assert decide(_v1(intent="없는 의도"), None, s).reasons == [ReviewReason.INVALID_CLASSIFICATION]


def test_v1_flow_review_reason_from_rule(client, customer_headers, admin_headers, fake_server):
    fake_server("취소 요청을 접수했어요.", fmt="v1", route="REVIEW", review_reasons=["R1"],
                routing_version="routing r=0.0023 c=0.993")
    d = client.post("/api/conversations", params={"wait": True}, json={"content": "주문 취소하고 싶어요."},
                    headers=customer_headers).json()
    rq = client.get(f"/api/admin/reviews/{d['inquiry_no']}", headers=admin_headers).json()["review_question"]
    assert [x["code"] for x in rq["analysis"]["reasons"]] == ["R1"]
    assert rq["ai_draft"]["text"] == "취소 요청을 접수했어요."


# ───────── 고객 상황 (AI 서버에 보내는 context) ─────────

def _order(status="DELIVERED", **parts) -> Order:
    o = Order(order_no="T-1", status=status, total_amount=39000, order_date=parts.pop("order_date", utcnow()))
    o.items = [OrderItem(product_name="린넨 셔츠", quantity=1, price=39000, amount=39000)]
    o.payment, o.shipping, o.refund = parts.get("payment"), parts.get("shipping"), parts.get("refund")
    return o


def test_order_context_matches_scenario_format():
    now = utcnow()
    assert order_context(None) == {}
    # 상품 준비 중 (R1 규칙에 필요한 order_status), 예상 도착일은 '오늘 기준 며칠'
    ship = Shipping(shipping_method="EXPRESS", status="PREPARING", estimated_delivery_date=now.date() + timedelta(days=1))
    pay = Payment(payment_method="EASY_PAY", payment_status="COMPLETED")
    assert order_context(_order("PREPARING", shipping=ship, payment=pay), now) == {
        "order_no": "T-1", "product_name": "린넨 셔츠", "order_status": "PREPARING", "total_amount": 39000,
        "payment_method": "EASY_PAY", "payment_status": "COMPLETED", "shipping_method": "EXPRESS",
        "shipping_status": "PREPARING", "estimated_delivery_in_days": 1}
    # 반품 거절 (R2) — 받은 지 12일, 반품 신청 3일 전
    ship = Shipping(shipping_method="STANDARD", status="DELIVERED", carrier_name="가상택배", tracking_number="TR-1",
                    estimated_delivery_date=date(2026, 1, 1), delivered_at=now - timedelta(days=12, hours=1))
    refund = Refund(refund_reason="DEFECT", refund_amount=39000, refund_status="REJECTED",
                    requested_at=now - timedelta(days=3))
    ctx = order_context(_order(shipping=ship, refund=refund), now)
    assert ctx["days_since_delivered"] == 12 and ctx["refund_status"] == "REJECTED"
    assert ctx["days_since_refund_requested"] == 3 and "estimated_delivery_in_days" not in ctx
    # 취소 완료 — 결제 취소 시각 기준 / 입금 대기 — 주문 후 몇 시간
    pay = Payment(payment_method="CREDIT_CARD", payment_status="CANCELED", updated_at=now - timedelta(days=1, hours=2))
    assert order_context(_order("CANCELED", payment=pay), now)["days_since_canceled"] == 1
    assert order_context(_order("PENDING", order_date=now - timedelta(hours=2, minutes=5)), now)["hours_since_order"] == 2
