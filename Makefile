.PHONY: test lint clean

SCRIPTS := gukebox.sh $(wildcard libs/*.sh)

test:
	pytest -v tests

lint:
	@for script in $(SCRIPTS); do bash -n "$$script" || exit 1; done
	shellcheck $(SCRIPTS)
	shfmt -i 4 -d $(SCRIPTS)
	ruff check .
	ruff format --check .

clean:
	find tests -type d -name __pycache__ -prune -exec rm -rf -- {} +
	rm -rf -- .pytest_cache .ruff_cache
