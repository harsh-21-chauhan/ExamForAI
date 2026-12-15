Invalid / interrupted calibration runs (excluded from valid pass@k per Liitos track brief §5):
- 20261215-080804-meta-00-fqnu (muse-spark-1.3): macOS python.org SSL CA bundle missing (CERTIFICATE_VERIFY_FAILED); fixed in eval_runner.py.
- 20261215-080812-gemini-00-cdhj (gemini-4-hydrogen): same SSL CA bundle issue; fixed in eval_runner.py.
- 20261215-081906-meta-00-tywo (muse-spark-1.3): eval_runner v1 bug (CONTEXT_SOFT_LIMIT=45000 wiped source files twice, breaking cache & causing reasoning loops) + 110-min host macOS sleep (09:01->10:51) triggering 75-min wall-clock timeout before any code edit; fixed in eval_runner.py v2 + caffeinate.
- 20261215-081916-gemini-00-jeuv (gemini-4-hydrogen): Google AI Studio Free Tier daily quota exhausted at step 16 (HTTP 429, limit=20 RPD for gemini-4-hydrogen) + v1 context-elision bug at step 13.
