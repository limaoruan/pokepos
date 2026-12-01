# PokéPOS 2.0

Sistema privado da PokéBottons para cadastrar bottons por PID e acompanhar recebimentos, custo e lucro. É um site estático/PWA, mobile first, hospedado no GitHub Pages e conectado ao Supabase para autenticação e dados. Feito por Ruan Oliveira Lima.

Esta pasta é a raiz destinada ao repositório GitHub `pokepos`. O pacote contém somente o PokéPOS 2.0.

## O que faz

A tela única **HISTÓRICO** mostra a quantidade de bottons cadastrados, excluindo posições **Com defeito**; **Custo** e **Lucro**, calculados apenas sobre valores recebidos; busca de lote por código e navegação de um lote por vez; busca pelos dois últimos dígitos do PID dentro do lote aberto; e as 100 posições PID desse lote. Toque em qualquer PID para cadastrá-lo, editar o valor, mudar o recebimento, marcar defeito, desfazer defeito ou liberar a posição.

Não há uma linha do tempo separada de operações: a tela e os totais refletem o estado atual dos PIDs.

## Faixa de lotes e PIDs

Há **1.000.000.000 lotes**, numerados de `0` a `999.999.999`, com códigos de `000-000-000` até `999-999-999`. Cada lote apresenta 100 PIDs, de `/00` a `/99`, totalizando 100 bilhões de endereços possíveis. O PID mantém o formato `PID-LLL-LLL-LLL/II`; o primeiro PID é `PID-000-000-000/00` e o último é `PID-999-999-999/99`.

Os lotes e as posições vazias são **virtuais**, gerados pelo código. O banco não recebe 1 bilhão de lotes nem 100 bilhões de linhas. Ele armazena somente posições cadastradas ou marcadas com defeito. A posição vazia pode ser aberta sem preparação prévia.

No campo de busca de lote, informe o código com ou sem hífens. Exemplo: `000-000-123` ou `000000123`. Os botões **Anterior** e **Próxima** navegam um lote por vez. A numeração começa em **Lote 0**, código `000-000-000`, e segue com **Lote 1**, **Lote 2** e assim por diante. A barra **Buscar pelo número do PID (00–99)** filtra o lote aberto pelos dois últimos dígitos do PID; por exemplo, `05` localiza o PID terminado em `/05`.

## Cadastro, defeito e recebimento

- Toque em um PID vazio e escolha **Cadastrado** ou **Com defeito**.
- Para cadastrar, informe o valor em reais. O valor deve ser maior que zero e pode ser editado depois.
- Marque **Ainda vou receber o valor** enquanto estiver pendente. Desmarcada, a posição fica como recebida. O status pode ser alterado posteriormente.
- Uma posição com defeito não entra na quantidade cadastrada nem nos cálculos financeiros. É possível desfazer a marcação.
- Ao editar um botton cadastrado, mudar valor ou recebimento recalcula os resumos imediatamente. Liberar uma posição ou transformá-la em defeito remove o valor cadastrado; o app pede confirmação.
- Posições vazias não precisam ser criadas no banco. Não é necessário fazer uma ação para cada PID que nunca foi usado.

### Regra de Custo e Lucro

Para cada valor **recebido**, 53,5% vão para Custo, com arredondamento sempre para cima ao centavo. O restante vai para Lucro. Exemplo para R$ 5,00: Custo R$ 2,68 e Lucro R$ 2,32. Valores pendentes não entram nos totais. Os totais são recalculados a partir dos registros atuais.

## Configuração do Supabase

1. No projeto Supabase, abra **SQL Editor**.
2. Execute o arquivo `setup_supabase.sql` inteiro. Ele cria a tabela, as funções e as permissões usadas pelo PokéPOS 2.0, sem apagar linhas ou tabelas que já existam.
3. Em **Authentication → Sign In / Providers**, mantenha desativado **Allow new users to sign up**. O aplicativo é privado.
4. Em `config.js`, confira a Project URL e a chave **publishable** (ou **anon**) do projeto. Nunca use chave `secret` ou `service_role` no site.

Se o SQL informar que `pid_registros` já existe com uma estrutura incompatível, interrompa a instalação e revise essa tabela antes de continuar. A tabela não libera acesso direto pela API REST. As leituras e alterações passam por funções RPC autorizadas para usuários autenticados. A única função pública é `pos_keepalive`, que consulta a tabela e devolve apenas `ok`.

## Publicação no GitHub Pages

1. Crie ou atualize o repositório público `pokepos` e envie o conteúdo desta pasta à raiz.
2. Em **Settings → Pages**, selecione **Deploy from a branch**, branch `main`, pasta `/ (root)`.
3. Aguarde a publicação e abra a URL do site; ela mantém o caminho do repositório GitHub Pages.
4. Entre com o usuário e a senha já existentes no Supabase e confirme que um lote abre e que uma edição aparece após recarregar.

Mantenha o cadastro público desativado. A chave publishable em `config.js` é feita para estar no cliente; as funções do banco e as permissões restringem as operações.

## Monitor de atividade no Checkly

O projeto Supabase gratuito pode pausar após período de baixa atividade. O monitor usa um navegador real a cada 6 horas e abre o PokéPOS na rota pública de keepalive. Essa rota chama uma RPC que lê a tabela de registros, mas não precisa de login e retorna apenas `ok`; não consulta nem registra dados de bottons no log.

**URL a abrir** (substitua pelo endereço final do site, se diferente):

```text
https://limaoruan.github.io/pokepos/?keepalive=1
```

**Browser Check (Playwright):**

```js
import { test, expect } from '@playwright/test'

test('PokéPOS consulta o Supabase sem expor dados', async ({ page }) => {
  const resposta = page.waitForResponse(r =>
    r.url().includes('/rest/v1/rpc/pos_keepalive'))
  await page.goto('https://limaoruan.github.io/pokepos/?keepalive=1')
  const r = await resposta
  expect(r.status()).toBe(200)
  expect(await r.json()).toBe('ok')
  console.log('Status: ' + r.status() + ' · keepalive: ok')
})
```

Configure o Checkly com frequência a cada 6 horas, localização **Round-robin**, **Parallel runs** desligado (aproximadamente 120 execuções mensais) e alertas por e-mail. Use **Run test**, confirme resultado verde, clique em **Save** e confira que o check está ativado e não silenciado. **Run test** sozinho não ativa o agendamento. Depois de 6 a 12 horas, confira as execuções agendadas no histórico.

Se o check falhar, abra o projeto Supabase e confira se está pausado; se estiver, selecione **Resume project**. Após erro de DNS, aguarde o endereço do Supabase voltar e rode o check novamente.

## PWA e funcionamento sem internet

No celular, abra o endereço do site e escolha **Instalar app** ou **Adicionar à tela inicial** no Android; no iPhone, use **Compartilhar → Adicionar à Tela de Início**. Sem internet, a interface pode abrir pelo cache, mas login, leitura e gravação precisam de conexão.

## Arquivos

- `index.html`: interface, autenticação e chamadas ao Supabase.
- `config.js`: Project URL e chave publishable/anon.
- `setup_supabase.sql`: cria a tabela, as funções e as permissões necessárias para o PokéPOS 2.0.
- `service-worker.js`, `manifest.webmanifest`: instalação e cache PWA.
- `logo.png`, ícones, favicons e `og-image.jpg`: identidade visual.
- `LICENCE.md`: licença do projeto.

## Licença

PokéPOS 2.0 está sob CC BY-SA 4.0. Consulte `LICENCE.md` para os termos e atribuição.

© 2026 Ruan Oliveira Lima · Instagram: https://www.instagram.com/limaoruan/
