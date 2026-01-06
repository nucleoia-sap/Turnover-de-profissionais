# CLAUDE.md

Este arquivo fornece orientação para o Claude Code (claude.ai/code) ao trabalhar com código neste repositório.

## Índice de Navegação

### Informações Gerais
- [Visão Geral do Projeto](#visão-geral-do-projeto)
- [Guia Rápido de Decisão](#guia-rápido-de-decisão)
- [Arquivos de Query Disponíveis](#arquivos-de-query-disponíveis)
- [Arquitetura de Dados](#arquitetura-de-dados)

### Abordagem Original (query.sql)
- [Lógica de Negócio - Cálculo de Turnover](#lógica-de-negócio---cálculo-de-turnover)
- [Pipeline de Análise (CTEs)](#pipeline-de-análise-ctes)
- [Executando as Análises](#executando-as-análises)

### Abordagem Nova (query_baseada_datas.sql)
- [Diferenças Fundamentais](#diferenças-fundamentais-em-relação-à-abordagem-original)
- [Pipeline de Análise Simplificado](#pipeline-de-análise-simplificado)
- [Casos de Uso](#casos-de-uso)
- [Quando Usar Cada Abordagem](#quando-usar-cada-abordagem)

### Operação e Manutenção
- [Validações Recomendadas](#validações-recomendadas-antes-de-executar)
- [Notas de Implementação](#notas-de-implementação)
- [Troubleshooting Comum](#troubleshooting-comum)
- [Histórico de Mudanças](#histórico-de-mudanças)

---

## Visão Geral do Projeto

Este repositório contém análises SQL para calcular métricas de turnover (rotatividade) de profissionais de saúde na rede municipal do Rio de Janeiro, utilizando dados do CNES (Cadastro Nacional de Estabelecimentos de Saúde).

## Guia Rápido de Decisão

| Critério | query.sql | query_baseada_datas.sql |
|----------|-----------|------------------------|
| **Base de análise** | Presença mensal (competências) | Datas formais de entrada/saída |
| **Definição de saída** | Ausência > 2 meses | Data de desligamento preenchida |
| **Profissionais** | Médicos, Enfermeiros, Agentes | Médicos, Enfermeiros |
| **Período** | 2024+ | Todo histórico |
| **Complexidade** | Alta (10 CTEs, window functions) | Baixa (5 CTEs, lógica direta) |
| **Melhor para** | Detectar ausências informais | Relatórios formais de RH |

## Arquivos de Query Disponíveis

**1. query.sql** - Abordagem baseada em competências mensais com gaps
- Analisa presença mensal dos profissionais (ano_competencia + mes_competencia)
- Implementa tolerância de ausência de até 2 meses
- Filtra dados a partir de 2024
- Inclui Médicos, Enfermeiros e Agentes

**2. query_baseada_datas.sql** - Abordagem baseada em datas de entrada/desligamento
- Utiliza campos `data_entrada_profissional` e `data_desligamento_profissional`
- Considera saída apenas quando data de desligamento está preenchida
- Analisa todo o histórico (sem filtro de ano)
- Inclui apenas Médicos e Enfermeiros
- **Recomendada para análises baseadas em RH formal**

## Arquitetura de Dados

### Fonte de Dados
- **Tabela BigQuery**: `rj-sms.saude_cnes.profissional_sus_rio_historico`
- **Granularidade temporal**: Dados mensais (ano_competencia + mes_competencia)
- **Escopo**: Estabelecimentos da rede municipal (estabelecimento_sms_indicador = 1)
- **Período de análise**: Varia conforme a query (query.sql: 2024+, query_baseada_datas.sql: histórico completo)

### Profissionais Categorizados
O sistema categoriza profissionais baseados no campo `cbo`:
- **Médicos**: Identificados por CBO contendo "MÉDICO" ou "MEDICO"
- **Enfermeiros**: Identificados por CBO contendo "ENFERMEIRO"
- **Agentes**: Identificados por CBO contendo "AGENTE" (apenas em query.sql)
- **Outros**: Demais profissionais (não incluídos nas análises atuais)

### Campos Principais do Schema
- **Identificação**: `cpf`, `cns`, `profissional_codigo_sus`
- **Estabelecimento**: `id_cnes`, `estabelecimento_nome_fantasia`, `estabelecimento_ap`
- **Profissional**: `nome`, `id_cbo`, `cbo`, `cbo_familia`
- **Vínculo**: `vinculacao`, `vinculo_tipo`, `carga_horaria_total`
- **Temporal**: `ano_competencia`, `mes_competencia`, `data_particao`
- **Histórico**: `data_entrada_profissional`, `data_desligamento_profissional`

---

# Abordagem Original: Competências Mensais (query.sql)

## Lógica de Negócio - Cálculo de Turnover

### Regra de Tolerância de Gaps
A análise implementa uma **tolerância de ausência de até 2 meses consecutivos** para considerar continuidade do vínculo:
- **Gap ≤ 2 meses**: Considerado o mesmo período de trabalho
- **Gap > 2 meses**: Caracteriza novo período de trabalho (possível recontratação)

### Pipeline de Análise (CTEs)
1. **dados_base**: Filtragem e categorização inicial de profissionais
2. **calculo_gaps**: Utiliza `LAG()` para calcular distância temporal entre registros
3. **flag_novos_periodos**: Identifica quebras de vínculo baseado na tolerância
4. **dados_com_ids**: Cria identificadores únicos por período de trabalho (`SUM()` cumulativa)
5. **periodos_consolidados**: Agrega períodos com métricas de duração e presença
6. **analise_profissional**: Define indicativo de saída e calcula médias individuais
7. **metricas_por_unidade**: Consolida métricas por estabelecimento
8. **metricas_total_rede**: Calcula média geral da rede

### Métricas Calculadas
- **total_profissionais**: Quantidade única de profissionais por estabelecimento
- **qtd_saidas_consolidada**: Número de profissionais com indicativo de saída (ausência > 2 meses da última competência)
- **pct_rotatividade_ajustada**: Percentual de rotatividade (saídas / total)
- **media_meses_consecutivos**: Média de duração temporal dos vínculos (incluindo gaps ≤ 2 meses)
- **media_meses_n_consecutivos**: Média de meses com presença real na folha

## Conceitos Importantes

### Diferença entre Métricas de Duração
- **Meses Consecutivos**: Duração temporal do vínculo ignorando gaps de até 2 meses
  - Exemplo: Jan, Fev, Abr, Mai = 5 meses consecutivos (Jan a Mai)
- **Meses Não Consecutivos**: Quantidade real de aparições na folha
  - Exemplo: Jan, Fev, Abr, Mai = 4 meses não consecutivos (4 registros reais)

### Critério de Saída
Um profissional é marcado como "saída" quando:
```sql
DATE_DIFF(data_maxima_base, ultima_presenca_geral, MONTH) > 2
```
Ou seja, ausente por mais de 2 meses da competência mais recente da base.

## Executando as Análises

### No BigQuery
```sql
-- Execute diretamente o conteúdo de query.sql
-- A query retorna resultados ordenados por rotatividade decrescente
-- Linha "-- TOTAL DA REDE (MÉDIA GERAL) --" aparece separada
```

### Modificações Comuns

**Alterar categorias de profissionais**:
Edite a seção `dados_base` (linhas 20-25 e 30) para incluir/excluir categorias.

**Ajustar tolerância de gaps**:
Modifique o valor `> 2` nas linhas 50 e 98 para aumentar/diminuir tolerância.

**Filtrar por Área Programática**:
Adicione filtro em `dados_base`:
```sql
WHERE ano_competencia >= 2024
  AND estabelecimento_sms_indicador = 1
  AND estabelecimento_ap = 'AP_DESEJADA'  -- Novo filtro
```

**Mudar período de análise**:
Altere `ano_competencia >= 2024` nas linhas 12 e 28.

## Considerações Técnicas

- A query utiliza **window functions** (`LAG`, `SUM OVER`) que exigem BigQuery Standard SQL
- O particionamento é feito por `(estabelecimento_nome_fantasia, cpf, tipo_profissional)`
- A ordenação final prioriza linhas de total no topo seguidas de rotatividade decrescente
- Valores NULL em `total_profissionais` são tratados com `NULLIF` para evitar divisão por zero

---

# Abordagem Nova: Datas de Entrada/Desligamento (query_baseada_datas.sql)

## Diferenças Fundamentais em Relação à Abordagem Original

### Fonte de Verdade
- **Original (query.sql)**: Infere vínculos através de presença mensal nas competências
- **Nova (query_baseada_datas.sql)**: Utiliza campos formais de RH (`data_entrada_profissional`, `data_desligamento_profissional`)

### Critério de Saída
- **Original**: Ausência > 2 meses da última competência
- **Nova**: `data_desligamento_profissional IS NOT NULL`

### Complexidade
- **Original**: 10 CTEs com window functions complexas
- **Nova**: 5 CTEs com lógica direta e simplificada

## Pipeline de Análise Simplificado

### 1. tabela
Mesma base de dados original.

### 2. vinculos_unicos
Identifica vínculos únicos através de combinações de:
- `estabelecimento_nome_fantasia`
- `cpf`
- `tipo_profissional` (apenas Médico e Enfermeiro)
- `data_entrada_profissional`
- `data_desligamento_profissional`

**Cálculo de Permanência**:
```sql
DATE_DIFF(data_desligamento_profissional, data_entrada_profissional, MONTH) + 1
```

**Indicativo de Saída**:
```sql
CASE WHEN data_desligamento_profissional IS NOT NULL THEN 1 ELSE 0 END
```

### 3. analise_profissional
Agrega por profissional individual:
- Conta vínculos totais por CPF/estabelecimento
- Soma saídas confirmadas
- Calcula média de permanência (apenas para vínculos com desligamento)

### 4. metricas_por_unidade
Consolida por estabelecimento de saúde:
- `total_profissionais`: COUNT(cpf) únicos
- `qtd_saidas_consolidada`: SUM(total_saidas)
- `media_meses_permanencia`: AVG para profissionais que saíram

### 5. metricas_total_rede
Mesma lógica da CTE anterior, mas agregando toda a rede.

## Métricas Resultantes

| Métrica | Descrição | Cálculo |
|---------|-----------|---------|
| `total_profissionais` | Profissionais únicos por estabelecimento | COUNT(DISTINCT cpf) |
| `qtd_saidas_consolidada` | Total de saídas confirmadas | SUM(indicativo_saida) |
| `pct_rotatividade_ajustada` | Percentual de rotatividade | (saídas / total) × 100 |
| `media_meses_permanencia` | Média de permanência para quem saiu | AVG(meses entre entrada e desligamento) |
| `media_meses_permanencia_real` | Compatibilidade com query original | Mesmo valor da métrica anterior |

## Casos de Uso

### Profissionais Ativos (sem desligamento)
- `indicativo_saida = 0`
- `meses_permanencia = NULL`
- **Incluídos** em `total_profissionais`
- **Excluídos** do cálculo de média de permanência

### Múltiplos Vínculos no Mesmo Estabelecimento
Profissional que sai e retorna gera vínculos separados:
```
Vínculo 1: entrada=2022-01-01, desligamento=2023-06-30
Vínculo 2: entrada=2024-01-15, desligamento=NULL (ativo)
```
Cada vínculo é analisado independentemente.

### Validações Implementadas
1. `data_entrada_profissional IS NOT NULL` - Exclui registros sem entrada
2. `data_desligamento >= data_entrada OR data_desligamento IS NULL` - Valida consistência temporal
3. Apenas estabelecimentos com `estabelecimento_sms_indicador = 1`

## Executando a Nova Query

### No BigQuery
```sql
-- Execute diretamente o conteúdo de query_baseada_datas.sql
-- Não há filtro de ano, analisa todo o histórico disponível
```

### Modificações Comuns

**Incluir mais categorias profissionais**:
Edite a CTE `vinculos_unicos` (linhas 11-16):
```sql
CASE
    WHEN UPPER(cbo) LIKE '%MEDICO%' OR UPPER(cbo) LIKE '%MÉDICO%' THEN 'Médico'
    WHEN UPPER(cbo) LIKE '%ENFERMEIRO%' THEN 'Enfermeiro'
    WHEN UPPER(cbo) LIKE '%TECNICO%ENFERMAGEM%' THEN 'Técnico de Enfermagem'  -- Novo
END AS tipo_profissional
```

**Filtrar por período específico**:
Adicione filtro na CTE `vinculos_unicos`:
```sql
WHERE estabelecimento_sms_indicador = 1
  AND data_entrada_profissional >= '2023-01-01'  -- Novo filtro
  AND (data_desligamento_profissional IS NULL OR data_desligamento_profissional <= '2024-12-31')
```

**Filtrar por Área Programática**:
Adicione na CTE `vinculos_unicos`:
```sql
WHERE estabelecimento_sms_indicador = 1
  AND estabelecimento_ap = '1.0'  -- Novo filtro
```

**Analisar apenas profissionais que saíram**:
Adicione filtro na CTE `vinculos_unicos`:
```sql
WHERE estabelecimento_sms_indicador = 1
  AND data_desligamento_profissional IS NOT NULL  -- Novo filtro
```

## Vantagens da Nova Abordagem

### ✅ Precisão
- Baseada em registros formais de RH, não em inferências
- Não depende de suposições sobre gaps de ausência
- Datas exatas de entrada e saída

### ✅ Simplicidade
- 50% menos CTEs (5 vs 10)
- Lógica mais direta e compreensível
- Manutenção facilitada

### ✅ Performance
- Menos window functions complexas
- Menos operações intermediárias
- Potencialmente mais rápida

### ✅ Flexibilidade
- Analisa todo histórico disponível
- Fácil filtrar por períodos específicos
- Identifica múltiplos vínculos do mesmo profissional

## Limitações e Considerações

### ⚠️ Dependência da Qualidade dos Dados
- Requer que `data_entrada_profissional` esteja preenchida
- Eficácia depende da completude de `data_desligamento_profissional`
- Registros históricos antigos podem não ter essas datas

### ⚠️ Profissionais Ativos
- Profissionais sem data de desligamento não entram na média de permanência
- Apenas contados no total de profissionais
- Para analisar tempo médio de serviço de ativos, seria necessário calcular até data atual

### ⚠️ Comparabilidade
- Resultados podem diferir significativamente da query original
- A abordagem de gaps pode capturar saídas informais não registradas
- Esta abordagem captura apenas saídas formalmente registradas

## Quando Usar Cada Abordagem

**Use query.sql quando:**
- Precisar capturar ausências informais (faltas prolongadas)
- Quiser análise baseada em presença mensal efetiva
- Focar em dados recentes (2024+)
- Incluir Agentes de Saúde na análise

**Use query_baseada_datas.sql quando:**
- Precisar de dados formais de RH para relatórios oficiais
- Quiser análise de todo o histórico
- Preferir simplicidade e clareza na lógica
- Focar apenas em Médicos e Enfermeiros
- Precisar identificar múltiplos vínculos do mesmo profissional

## Exemplo de Saída

```
| estabelecimento_nome_fantasia     | tipo_profissional | total_profissionais | qtd_saidas | pct_rotatividade | media_permanencia |
|-----------------------------------|-------------------|---------------------|------------|------------------|-------------------|
| -- TOTAL DA REDE (MÉDIA GERAL) -- | Médico            | 1250                | 320        | 25.60            | 18.3              |
| -- TOTAL DA REDE (MÉDIA GERAL) -- | Enfermeiro        | 2100                | 450        | 21.43            | 22.7              |
| HOSPITAL MUNICIPAL SOUZA AGUIAR   | Médico            | 85                  | 28         | 32.94            | 15.2              |
| CF RINALDO DE LAMARE              | Enfermeiro        | 42                  | 12         | 28.57            | 19.8              |
```

## Validações Recomendadas Antes de Executar

### Para query_baseada_datas.sql

**1. Verificar preenchimento das datas**:
```sql
SELECT
    COUNT(*) AS total_registros,
    COUNTIF(data_entrada_profissional IS NULL) AS sem_data_entrada,
    COUNTIF(data_desligamento_profissional IS NOT NULL) AS com_desligamento,
    ROUND(100.0 * COUNTIF(data_entrada_profissional IS NULL) / COUNT(*), 2) AS pct_sem_entrada,
    ROUND(100.0 * COUNTIF(data_desligamento_profissional IS NOT NULL) / COUNT(*), 2) AS pct_com_desligamento
FROM `rj-sms.saude_cnes.profissional_sus_rio_historico`
WHERE estabelecimento_sms_indicador = 1
    AND (UPPER(cbo) LIKE '%MEDICO%' OR UPPER(cbo) LIKE '%MÉDICO%' OR UPPER(cbo) LIKE '%ENFERMEIRO%');
```

**2. Verificar consistência temporal**:
```sql
SELECT
    COUNT(*) AS registros_inconsistentes
FROM `rj-sms.saude_cnes.profissional_sus_rio_historico`
WHERE estabelecimento_sms_indicador = 1
    AND data_entrada_profissional IS NOT NULL
    AND data_desligamento_profissional IS NOT NULL
    AND data_desligamento_profissional < data_entrada_profissional;
```

**3. Testar com amostra antes da execução completa**:
```sql
-- Adicione LIMIT 1000 ao final da query para teste inicial
-- Valide os resultados antes de executar sem limite
```

### Para query.sql

**1. Verificar última competência disponível**:
```sql
SELECT
    MAX(CAST(CONCAT(ano_competencia, '-', mes_competencia, '-01') AS DATE)) AS ultima_competencia
FROM `rj-sms.saude_cnes.profissional_sus_rio_historico`
WHERE ano_competencia >= 2024;
```

**2. Validar distribuição de registros por competência**:
```sql
SELECT
    ano_competencia,
    mes_competencia,
    COUNT(DISTINCT cpf) AS profissionais_unicos,
    COUNT(*) AS total_registros
FROM `rj-sms.saude_cnes.profissional_sus_rio_historico`
WHERE ano_competencia >= 2024
    AND estabelecimento_sms_indicador = 1
GROUP BY ano_competencia, mes_competencia
ORDER BY ano_competencia, mes_competencia;
```

---

## Notas de Implementação

### Estrutura de Arquivos
```
.
├── query.sql                    # Abordagem original baseada em competências
├── query_baseada_datas.sql      # Nova abordagem baseada em datas de RH
├── schema.sql                   # Documentação do schema da tabela
└── CLAUDE.md                    # Este arquivo
```

### Convenções de Código SQL

**Nomenclatura de CTEs**:
- Use nomes descritivos que explicam o propósito: `vinculos_unicos`, `analise_profissional`
- Evite abreviações: prefira `metricas_por_unidade` ao invés de `mpu`

**Comentários**:
- Cada CTE deve ter um comentário explicando seu propósito
- Comentários em linha para lógica complexa (CASE, window functions)
- Documentar regras de negócio específicas

**Formatação**:
- Indentação de 4 espaços
- Palavras-chave SQL em MAIÚSCULAS (SELECT, FROM, WHERE)
- Nome de colunas e tabelas em snake_case minúsculo
- Quebrar linhas longas para manter legibilidade (máximo ~100 caracteres)

### Performance e Otimização

**Para queries em produção**:
1. Sempre testar com `LIMIT` primeiro
2. Verificar estimativas de processamento no BigQuery antes de executar
3. Considerar materializar CTEs intermediários se a query for executada frequentemente
4. Monitorar custo de processamento (bytes processados)

**Particionamento**:
- A tabela base usa `data_particao` para particionamento
- Sempre que possível, adicionar filtro de partição para reduzir custo
- Exemplo: `WHERE data_particao >= '2024-01-01'`

### Troubleshooting Comum

**Erro: "Resources exceeded during query execution"**
- Solução: Adicionar filtros de partição ou limitar período de análise

**Resultados vazios na query_baseada_datas.sql**
- Verificar se `data_entrada_profissional` está preenchida
- Pode ser que registros antigos não tenham esse campo

**Divergência grande entre as duas queries**
- Normal: as metodologias são diferentes
- query.sql captura ausências informais
- query_baseada_datas.sql captura apenas desligamentos formais

**Performance lenta**
- Verificar se há filtros de partição
- Considerar usar `SELECT DISTINCT` ao invés de `GROUP BY` quando apropriado
- Verificar uso de window functions desnecessárias

---

## Histórico de Mudanças

### Versão 2.0 - query_baseada_datas.sql (Janeiro 2026)

**Motivação**: Simplificar análise e utilizar dados formais de RH

**Principais mudanças**:
- ✅ Removida lógica de gaps e tolerância de 2 meses
- ✅ Uso de `data_entrada_profissional` e `data_desligamento_profissional`
- ✅ Redução de 10 para 5 CTEs (50% menos complexidade)
- ✅ Removido filtro de ano, analisa histórico completo
- ✅ Removida categoria "Agente", mantido apenas Médicos e Enfermeiros
- ✅ Eliminadas window functions complexas (LAG, SUM OVER)
- ✅ Permanência calculada diretamente entre datas

**Impacto esperado**:
- Maior precisão com dados formais de RH
- Melhor performance (menos CTEs e window functions)
- Lógica mais clara e manutenível
- Possibilidade de análise histórica completa

**Compatibilidade**:
- Mantidas mesmas métricas de saída para compatibilidade
- Resultados podem divergir da versão original (metodologia diferente)
- query.sql mantida para retrocompatibilidade

### Versão 1.0 - query.sql (Original)

**Características**:
- Análise baseada em competências mensais
- Tolerância de gaps de até 2 meses
- Foco em dados recentes (2024+)
- Inclui Médicos, Enfermeiros e Agentes
