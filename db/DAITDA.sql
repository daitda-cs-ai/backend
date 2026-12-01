SELECT
    id,
    customer_id,
    conversation_id,
    content,
    status
FROM cs_chatbot.inquiry
ORDER BY id DESC
LIMIT 5;