#!/bin/bash
# 시계를 확인해 맞추고 AWS에 새로 로그인합니다. 자원은 만들거나 지우지 않습니다.
REAL=$(curl -sI -m 10 https://aws.amazon.com | grep -i '^date:' | cut -d' ' -f2- | tr -d '\r')
if [ -z "$REAL" ]; then echo "인터넷 시간을 가져오지 못했습니다."; exit 1; fi
DIFF=$(( $(date -d "$REAL" +%s) - $(date +%s) ))
echo "시계 차이: ${DIFF}초"
if [ "${DIFF#-}" -gt 5 ]; then
  echo "시계를 맞춥니다."
  sudo date -s "$REAL" || exit 1
fi
unset AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN AWS_CREDENTIAL_EXPIRATION
export AWS_PROFILE=signin
aws logout --profile signin >/dev/null
aws login --remote --profile signin && aws sts get-caller-identity --query Arn --output text
