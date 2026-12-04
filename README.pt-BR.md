# FC Trade Manager — Ambiente

[English](README.md) | **Português (BR)**

![Docker](https://img.shields.io/badge/Docker-Compose-2496ED?logo=docker&logoColor=white)
![PostgreSQL](https://img.shields.io/badge/PostgreSQL-17-4169E1?logo=postgresql&logoColor=white)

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
- [Observações](#observações)
- [Repositórios relacionados](#repositórios-relacionados)

---

## Arquivos

| Arquivo | Para quê |
| --- | --- |
| `docker-compose.yml` | Ambiente base: PostgreSQL 17, job de migração (EF Core), API e front (profile `ui`) |
| `docker-compose.test.yml` | Modo de teste, usado por cima do base: simulação de preços desligada e intervalo de alertas de 5 s |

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

## Observações

- Ao mudar `API_PORT`, reconstrua o front (`--build`): a URL da API entra no build.
- O banco é publicado em `127.0.0.1:5432`. Se outro PostgreSQL já usa essa porta, defina `DB_PORT=5433`.
- Nunca use estes valores padrão fora do ambiente local ou de CI.
- Em pipeline, rode os testes no runner contra `localhost`. Dentro da rede do compose a API é `http://api:8080`, mas o front tem `localhost:5041` embutido para o navegador.

## Repositórios relacionados

[backend](https://github.com/fc-trade-manager/backend) · [frontend](https://github.com/fc-trade-manager/frontend) · [docs](https://github.com/fc-trade-manager/docs) · [api-testing](https://github.com/fc-trade-manager/api-testing) · [e2e-testing](https://github.com/fc-trade-manager/e2e-testing) · [performance-testing](https://github.com/fc-trade-manager/performance-testing)
