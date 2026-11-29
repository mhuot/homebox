#!/usr/bin/env bash
# Regenerate the API docs and TypeScript types that are committed in the repo,
# with the same steps as upstream's `task swag` and `task typescript-types`.
# Needs go, node and pnpm on PATH. Run from anywhere in the repo.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"

swag_version=$(awk '$1 == "github.com/swaggo/swag" {print $2}' backend/go.mod)
gopath=$(go env GOPATH)
export PATH="$gopath/bin:$PATH"
go install "github.com/swaggo/swag/cmd/swag@${swag_version}"

(
  cd backend/app/api/static
  swag init --dir=../,../../../internal/core/services,../../../internal/data/repo --parseDependency -q
  npx -y -p swagger2openapi swagger2openapi --outfile ./docs/openapi-3.json ./docs/swagger.json
  npx -y -p swagger2openapi swagger2openapi --yaml --outfile ./docs/openapi-3.yaml ./docs/swagger.json
  cp docs/swagger.json ../../../../docs/public/api/swagger-2.0.json
  cp docs/swagger.yaml ../../../../docs/public/api/swagger-2.0.yaml
  cp docs/openapi-3.json ../../../../docs/public/api/openapi-3.0.json
  cp docs/openapi-3.yaml ../../../../docs/public/api/openapi-3.0.yaml
)

pnpm dlx swagger-typescript-api generate --no-client --modular \
  --path ./backend/app/api/static/docs/swagger.json --output ./frontend/lib/api/types >/dev/null
go run ./backend/app/tools/typegen/main.go ./frontend/lib/api/types/data-contracts.ts >/dev/null
