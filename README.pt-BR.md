# FC Trade Manager — Ambiente

[English](README.md) | **Português (BR)**

![Docker](https://img.shields.io/badge/Docker-Compose-2496ED?logo=docker&logoColor=white)
![PostgreSQL](https://img.shields.io/badge/PostgreSQL-17-4169E1?logo=postgresql&logoColor=white)
[![qa](https://github.com/fc-trade-manager/environment/actions/workflows/qa.yml/badge.svg)](https://github.com/fc-trade-manager/environment/actions/workflows/qa.yml)

Docker Compose do [FC Trade Manager](https://github.com/fc-trade-manager/backend): sobe o banco, a API e, opcionalmente, o front. Serve para desenvolvimento local e para os testes automatizados (API, E2E e performance).

> **Projeto de fã não oficial.** Não é afiliado, endossado nem conectado à Electronic Arts. Todos os dados são fictícios.

---

## Sumário

- [Arquivos](#arquivos)
- [Pré-requisitos](#pré-requisitos)
- [Comandos](#comandos)
- [Qual modo usar](#qual-modo-usar)
- [Carregando os dados](#carregando-os-dados)
- [Acesso ao banco](#acesso-ao-banco)
- [Variáveis](#variáveis)
- [Integração contínua (pipeline de QA)](#integração-contínua-pipeline-de-qa)
- [Observações](#observações)
- [Repositórios relacionados](#repositórios-relacionados)

---

## Arquivos

| Arquivo | Para quê |
| --- | --- |
| `docker-compose.yml` | Ambiente base: PostgreSQL 17, job de migração (EF Core), API e front (profile `ui`) |
| `docker-compose.test.yml` | Modo de teste, usado por cima do base: simulação de preços desligada e intervalo de alertas de 5 s |
| `scripts/` | Scripts usados pelo pipeline de CI (um inicia a stack em modo de teste e o outro gera o histórico de preços) |
| `.github/` | QA workflow e setup do Actions |

## Pré-requisitos

- Docker com Compose v2.
- Os repositórios `backend` e `frontend` clonados ao lado deste:

```text
fc-trade-manager/
├── backend/
├── frontend/
└── environment/   <- este repositório
```

Não é preciso `.env`: os valores padrão são só para uso local e de teste.

## Comandos

Rode dentro da pasta `environment`.

| Objetivo | Comando |
| --- | --- |
| Banco + API | `docker compose up -d --build --wait` |
| Banco + API + front | `docker compose --profile ui up -d --build --wait` |
| Modo de teste (API / k6) | `docker compose -f docker-compose.yml -f docker-compose.test.yml up -d --build --wait` |
| Modo de teste + front (E2E) | `docker compose -f docker-compose.yml -f docker-compose.test.yml --profile ui up -d --build --wait` |
| Ver o estado | `docker compose ps` |
| Logs da API | `docker compose logs -f api` |
| Reiniciar só a API | `docker compose restart api` |
| Reconstruir após mudar código | `docker compose up -d --build api` |
| Parar (mantém o banco) | `docker compose down` |
| Parar e apagar o banco | `docker compose down -v` |

Com o ambiente no ar: API em `http://localhost:5041`, front em `http://localhost:5173`, PostgreSQL em `127.0.0.1:5432`.

![docker](docs/img/docker.png)

## Qual modo usar

| Uso | Modo |
| --- | --- |
| Desenvolvimento e demo | Base (simulação ligada, alertas a cada 60 s) |
| Testes de API (Newman) | Teste |
| E2E (Playwright) | Teste + `--profile ui` |
| Performance (k6) | Teste |

No modo de teste a simulação fica desligada, para nenhum preço automático alterar a variação de 24 h ou disparar alertas, e o intervalo de 5 s evita esperar 1 minuto pelos alertas.

## Carregando os dados

O catálogo (`cards.csv`) é importado quando a API sobe. O histórico de preços é carregado à parte, pelo [script de seed de preços](https://github.com/fc-trade-manager/price-seed-script). Depois de um `down -v` o banco volta vazio, então repita os passos:

```powershell
# 1) sobe tudo; a API importa o catálogo
docker compose --profile ui up -d --build --wait

# 2) importa o histórico de preços (o PowerShell não aceita "<")
Get-Content price_seed.sql -Raw | docker exec -i fc-trade-manager-db-1 psql -U postgres -d fctrademanager

# 3) só no modo base: reinicia a API para a simulação continuar do último preço do seed
docker compose restart api
```

No modo de teste a simulação fica desligada, então o passo 3 não é necessário. Gere o `price_seed.sql` de novo se ele for antigo: o histórico termina no dia em que foi gerado, e um seed velho deixa a variação de 24 h e os sparklines errados.

## Acesso ao banco

```bash
docker compose exec db psql -U postgres -d fctrademanager
```

Para executar um arquivo SQL de outra pasta, envie-o ao container: `Get-Content arquivo.sql -Raw | docker exec -i fc-trade-manager-db-1 psql -U postgres -d fctrademanager`.

## Variáveis

Qualquer valor pode ser trocado pelo shell, por exemplo `API_PORT=5050 docker compose up -d` (PowerShell: `$env:API_PORT=5050; docker compose up -d`).

| Variável | Padrão |
| --- | --- |
| `API_PORT` | `5041` |
| `WEB_PORT` | `5173` |
| `DB_PORT` | `5432` |
| `POSTGRES_DB` / `POSTGRES_USER` / `POSTGRES_PASSWORD` | `fctrademanager` / `postgres` / `postgres` |
| `JWT_SECRET` | segredo de desenvolvimento (mín. 32 bytes) |
| `API_ENVIRONMENT` | `Production` |
| `PRICE_SIMULATION_ENABLED` | `true` |
| `PRICE_ALERT_INTERVAL_SECONDS` | `60` |

## Integração contínua (pipeline de QA)

O workflow `qa` ([`.github/workflows/qa.yml`](.github/workflows/qa.yml)) roda as três suítes automatizadas contra um ambiente novo e descartável, em um runner hospedado do GitHub. Ele fica neste repositório porque é aqui que estão os arquivos do Compose: todas as suítes precisam do mesmo ambiente, então a lógica existe em um lugar só.

### Como funciona

```text
Run workflow (manual)
   │
   ├── api   → Newman         (stack em modo de teste)
   ├── e2e   → Playwright     (stack em modo de teste + front)
   └── perf  → k6             (stack em modo de teste)
   │
   └── summary (resultado de cada suíte)
```

Os três jobs rodam em paralelo. **Cada job tem o próprio stack**, então nenhuma suíte enxerga dados escritos por outra. Os preços são globais na aplicação, então compartilhar um banco faria as suítes interferirem entre si.

Todos os jobs fazem a mesma preparação, pela action composta [`setup-stack`](.github/actions/setup-stack/action.yml):

1. Faz checkout de `backend`, `frontend`, `price-seed-script` e do repositório da suíte, **lado a lado** (o Compose faz build a partir de `../backend` e `../frontend`).
2. O [`scripts/up-test-env.sh`](scripts/up-test-env.sh) sobe o stack em modo de teste (`docker-compose.test.yml`), com o front só no E2E, e espera ficar saudável.
3. O [`scripts/load-prices.sh`](scripts/load-prices.sh) espera o catálogo de cartas ser importado, gera um histórico de preços **novo** com o `price-seed-script` e o carrega. O histórico é gerado a cada execução, então as datas são sempre recentes.

Depois, cada job roda a sua suíte:

| Job | Suíte | O que roda |
| --- | --- | --- |
| `api` | [api-testing](https://github.com/fc-trade-manager/api-testing) | `npm run test:seeded` (Newman) |
| `e2e` | [e2e-testing](https://github.com/fc-trade-manager/e2e-testing) | `npm test` (Chromium e o projeto mobile 360×800) |
| `perf` | [performance-testing](https://github.com/fc-trade-manager/performance-testing) | `PREP`, o SQL de volume e depois PF-01, PF-02, PF-03 e PF-05 em sequência |

O teste de estresse PF-04 não faz parte da pipeline: em um runner compartilhado de 2 vCPUs, a API, o banco e o k6 disputam a mesma CPU, então o ponto de quebra que ele encontraria diria mais sobre o runner do que sobre a aplicação.

### Como executar

1. Abra **Actions → qa → Run workflow**.
2. Escolha a branch, a tag ou o SHA de `backend` e `frontend` (padrão `main`).
3. Marque as suítes a rodar: `run_api`, `run_e2e` e `run_perf`. Rodar um job por vez ajuda na depuração; o `perf` é o mais lento (cerca de 40 minutos).

### Resultados

- O job **summary** escreve o resultado de cada suíte no resumo da execução.
- Os relatórios são enviados como artefatos e guardados por 14 dias: `api-reports`, `e2e-report` (relatório HTML, traces, vídeos e screenshots de falhas) e `perf-reports` (JSON e HTML por cenário).
- Se um job falha, as últimas 200 linhas dos logs do Compose aparecem no log do job.
- O stack é sempre removido no fim (`down -v`), mesmo quando o job falha.

![pipeline](docs/img/pipeline.png)

### Decisões de projeto

- **YAML fino, lógica em scripts.** O workflow só chama os scripts e a action composta. Os mesmos scripts rodariam em outro sistema de CI, então uma migração futura para o Azure DevOps é reescrever um YAML pequeno.
- **O seed espera o catálogo.** Se o histórico de preços fosse carregado antes de a API importar as cartas, o SQL inseriria zero linhas sem nenhum erro. O `load-prices.sh` consulta a tabela `Cards` antes.
- **As suítes rodam no runner, não dentro de containers.** Os testes acessam o stack por `localhost`. Dentro da rede do Compose a API seria `http://api:8080`, mas o front tem `localhost:5041` embutido no build para o navegador.
- **Um limite que falha não interrompe os outros cenários.** No job `perf` cada cenário do k6 usa `if: ${{ !cancelled() }}`, então todos os relatórios são gerados mesmo se um threshold falhar. O job continua terminando vermelho.
- **Repositórios públicos.** Todos os repositórios são públicos, então os checkouts não precisam de token e os runners hospedados são gratuitos.

### Limites de performance no runner

Resultados em um runner compartilhado de 2 vCPUs são indicativos, não absolutos. Se um limite de p95 falhar só por causa da CPU do runner, dá para afrouxá-lo com as variáveis `T_READ` e `T_WRITE` no job `perf` (veja o comentário no workflow), sem mudar o plano de testes. Compare execuções somente com execuções no mesmo tipo de runner.

## Observações

- Ao mudar `API_PORT`, reconstrua o front (`--build`): a URL da API entra no build.
- O banco é publicado em `127.0.0.1:5432`. Se outro PostgreSQL já usa essa porta, defina `DB_PORT=5433`.
- Nunca use estes valores padrão fora do ambiente local ou de CI.
- Em pipeline, rode os testes no runner contra `localhost`. Dentro da rede do compose a API é `http://api:8080`, mas o front tem `localhost:5041` embutido para o navegador.

## Repositórios relacionados

[backend](https://github.com/fc-trade-manager/backend) · [frontend](https://github.com/fc-trade-manager/frontend) · [docs](https://github.com/fc-trade-manager/docs) · [api-testing](https://github.com/fc-trade-manager/api-testing) · [e2e-testing](https://github.com/fc-trade-manager/e2e-testing) · [performance-testing](https://github.com/fc-trade-manager/performance-testing)
