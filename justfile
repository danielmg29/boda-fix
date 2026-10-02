# One command per task. Run `just` to see them all.
set dotenv-load

default:
    @just --list

# first-time setup: backend packages, the databases, the app's packages and generated code
bootstrap:
    cp -n .env.example .env || true
    cd backend && uv sync
    docker compose -f infra/compose.yaml up -d db redis mailpit
    just migrate
    cd app && flutter pub get
    just app-gen

# the whole backend in containers (the emulator reaches it at http://10.0.2.2:8000)
up:
    docker compose -f infra/compose.yaml up -d --build

down:
    docker compose -f infra/compose.yaml down

migrate:
    cd backend && uv run python manage.py makemigrations && uv run python manage.py migrate

seed:
    docker compose -f infra/compose.yaml exec api python manage.py seed_demo

# export the contract from the backend, then regenerate the app's code from it
contract:
    cd backend && uv run python manage.py contract export
    just app-gen

# tokens, contract code and Drift code: everything in app/lib that ends in .g.dart
app-gen:
    cd app && dart run tool/gen_tokens.dart
    cd app && dart run tool/gen_contract.dart
    cd app && dart run build_runner build --delete-conflicting-outputs

# run the app on the emulator, with the demo accounts on the sign-in screen
run:
    cd app && flutter run --dart-define=DEMO=true

test:
    cd backend && uv run pytest
    cd app && flutter test

# what CI runs: lint, contract drift, analyzer, all tests
check:
    cd backend && uv run ruff check apps core config tests && uv run python manage.py contract check && uv run pytest
    cd app && flutter analyze --no-fatal-infos && flutter test

# a signed release: tag it and let GitHub build and publish the APK
release version:
    git tag v{{version}} && git push origin v{{version}}
