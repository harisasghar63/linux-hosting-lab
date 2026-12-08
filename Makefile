.PHONY: lint test check

lint:
	find . -path ./.git -prune -o -name "*.sh" -print0 | xargs -0 -r shellcheck -x

test:
	bats tests/

check: lint test
