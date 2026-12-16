"""AI 서버 입출력 형식. 모델 팀에 전달하는 문서: docs/AI_SERVER_CONTRACT.md

백엔드는 질문(+ 같은 채팅의 이전 대화, 고객 상황)을 보내고, AI 서버가 분류·정책 검색·답변 생성과
자동답변 판단(route)을 한 번에 해서 돌려줍니다. 판단 기준은 AI 서버가 평가 데이터로 정한 것을 씁니다(ai-server S2 s2-03).
"""
from typing import Literal, Protocol

from pydantic import BaseModel, Field

from app.config import get_settings


class HistoryItem(BaseModel):
    role: Literal["customer", "assistant"]
    content: str


class AIRequest(BaseModel):
    inquiry_no: str
    question: str
    history: list[HistoryItem] = Field(default_factory=list, description="같은 채팅의 이전 대화 (오래된 순). AI 서버가 안 쓰면 무시해도 됨")
    context: dict = Field(default_factory=dict, description="고객이 고른 주문의 상태 (services/customer_context.py, "
                          "'선택 안 함'이면 {}). AI 서버가 상황 규칙과 답변에 씀")


class AISource(BaseModel):
    document_key: str | None = Field(None, description="정책 문서 키 (팀 DB policy_document.document_key와 같으면 자동 연결)")
    chunk_index: int | None = Field(None, description="문서 안의 조각 순서 (0부터)")
    title: str
    text: str
    score: float | None = Field(None, description="검색 관련도. 0~1 권장")


class AIResult(BaseModel):
    category: str | None = None
    intent: str | None = None
    category_confidence: float | None = None
    intent_confidence: float | None = None
    answer: str = ""
    sources: list[AISource] = []
    score_metric: str | None = Field(None, description="sources.score를 계산한 방식 (예: cosine_similarity)")
    model: str | None = None
    # 자동답변 판단 (AI 서버가 줄 때만. 없으면 백엔드가 신뢰도 기준으로 판단 — 가짜 AI(mock)·옛 /chat 형식)
    route: Literal["ANSWER", "REVIEW", "OUT_OF_SCOPE", "CONTENTLESS"] | None = Field(
        None, description="ANSWER=AI 답변 자동 전송, REVIEW=담당자 검토, OUT_OF_SCOPE·CONTENTLESS=정해진 안내문 자동 전송")
    review_reasons: list[str] = Field(default_factory=list, description="REVIEW 이유 코드 (R1~R7, NO_POLICY_BASIS, …)")
    retrieval_score: float | None = Field(None, description="가장 관련 있는 정책 조각의 점수 (0~1)")
    routing_version: str | None = Field(None, description="판단 기준 기록 (예: 'routing r=0.0023 c=0.993')")
    prompt_version: str | None = None


class AIClient(Protocol):
    def answer(self, request: AIRequest) -> AIResult: ...


def get_ai_client() -> AIClient:
    if get_settings().ai_mode == "http":
        from app.plugins.http_ai import HttpAIClient
        return HttpAIClient()
    from app.plugins.mock_ai import MockAIClient
    return MockAIClient()
