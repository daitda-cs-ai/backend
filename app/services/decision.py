"""자동답변 판단 — 챗봇이 바로 보낼지, 관리자 검토로 넘길지.

1) AI 서버가 판단(route)을 주면 그대로 따릅니다 (기본, ai-server /v1/answer).
   AI 서버는 상황 규칙(정책상 담당자 확인 상황) + 정책 검색 점수 + 분류 신뢰도로 판단하고, 기준값은 평가 데이터로 정했습니다
   (ai-server evaluation/results/threshold_choice.json). 판단 코드가 평가와 서비스에서 같아서 평가 결과를 그대로 믿을 수 있습니다.
   - REVIEW → 검토. 이유 코드(R1~R7, NO_POLICY_BASIS, LOW_CONFIDENCE, ANSWER_NOT_FOUND)를 그대로 기록
   - ANSWER, OUT_OF_SCOPE(범위 밖 안내문), CONTENTLESS(내용 없는 메시지 안내문) → 자동 전송
2) route가 없으면(가짜 AI mock, 옛 /chat 형식) 신뢰도 기준(REVIEW_MIN_CONFIDENCE, 기본 0.8)으로 판단합니다.
   - 신뢰도 = 카테고리·의도 신뢰도 중 작은 값. 신뢰도가 없으면 기준을 확인할 수 없으므로 검토
   - 추가 규칙(검색 관련도, 항상 검토할 의도, 짧은 답변)은 이 경우에만 쓰며 기본은 꺼져 있습니다 (.env에서 켬)
어느 경우든 항상 검토: AI 서버 오류, 빈 답변, 정의되지 않은 카테고리·의도 (보낼 답변이 없거나 라벨이 깨져 있음)
"""
from dataclasses import dataclass, field

from app.config import Settings
from app.enums import CATEGORY_INTENTS, INTENT_TO_CATEGORY, ReviewReason

AUTO_ROUTES = {"ANSWER", "OUT_OF_SCOPE", "CONTENTLESS"}
from app.plugins.ai_client import AIResult


@dataclass
class Decision:
    auto_send: bool
    reasons: list[ReviewReason] = field(default_factory=list)


def decide(result: AIResult | None, error: str | None, s: Settings) -> Decision:
    if error is not None or result is None:
        return Decision(False, [ReviewReason.AI_ERROR])

    reasons: list[ReviewReason] = []
    answer = (result.answer or "").strip()

    if not answer:
        reasons.append(ReviewReason.EMPTY_ANSWER)
    if (result.intent not in INTENT_TO_CATEGORY
            or result.category not in CATEGORY_INTENTS
            or INTENT_TO_CATEGORY[result.intent] != result.category):
        reasons.append(ReviewReason.INVALID_CLASSIFICATION)

    if result.route is not None:          # AI 서버의 판단을 따름
        if result.route not in AUTO_ROUTES:
            reasons.extend(_ai_reason(code) for code in result.review_reasons or ["AI_REVIEW"])
        return Decision(auto_send=not reasons, reasons=list(dict.fromkeys(reasons)))

    # route가 없을 때: 신뢰도 기준
    given = [c for c in (result.category_confidence, result.intent_confidence) if c is not None]
    if not given:
        reasons.append(ReviewReason.NO_CONFIDENCE)
    elif min(given) < s.review_min_confidence:
        reasons.append(ReviewReason.LOW_CONFIDENCE)

    # 추가 규칙 (기본 꺼짐)
    if s.review_low_retrieval_enabled:
        scores = [src.score for src in result.sources if src.score is not None]
        if not result.sources or (scores and max(scores) < s.review_min_retrieval_score):
            reasons.append(ReviewReason.LOW_RETRIEVAL_SCORE)
    if s.review_always_intents_enabled and result.intent in s.review_always_intents:
        reasons.append(ReviewReason.ALWAYS_REVIEW_INTENT)
    if s.review_short_answer_enabled and answer and len(answer) < s.review_min_answer_chars:
        reasons.append(ReviewReason.SHORT_ANSWER)

    return Decision(auto_send=not reasons, reasons=reasons)


def _ai_reason(code: str) -> ReviewReason:
    """AI 서버의 이유 코드 → 검토 사유. 모르는 코드는 'AI 서버가 검토로 판단'."""
    try:
        return ReviewReason(code)
    except ValueError:
        return ReviewReason.AI_REVIEW
