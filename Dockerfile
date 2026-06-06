FROM public.ecr.aws/lambda/python:3.12

ARG BUILD_SHA=unknown
LABEL org.opencontainers.image.revision=${BUILD_SHA}

# Install uv for fast, reproducible dependency installs
COPY --from=ghcr.io/astral-sh/uv:latest /uv /usr/local/bin/uv

WORKDIR ${LAMBDA_TASK_ROOT}

COPY pyproject.toml uv.lock ./
# --no-dev excludes test/lint deps; --no-install-project skips installing the
# package itself (src/ is copied separately and Lambda doesn't need it editable)
RUN uv export --frozen --no-dev --no-emit-project -o requirements.txt \
 && pip install --no-cache-dir -r requirements.txt \
 && rm requirements.txt

COPY src/ .

CMD ["handler.lambda_handler"]
