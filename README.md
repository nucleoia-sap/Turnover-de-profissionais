# Análise de Turnover de Profissionais de Saúde - SMS Rio de Janeiro

## 📋 Sobre o Projeto

Este projeto contém análises SQL para calcular métricas de **turnover (rotatividade)** de profissionais de saúde na rede municipal do Rio de Janeiro. Os dados são provenientes do **CNES (Cadastro Nacional de Estabelecimentos de Saúde)** e possibilitam entender padrões de permanência e saída de profissionais nas unidades de saúde.

### 🎯 Objetivos

- Medir a taxa de rotatividade de profissionais por estabelecimento
- Calcular o tempo médio de permanência de profissionais que deixaram a rede
- Identificar estabelecimentos com maior/menor rotatividade
- Fornecer dados para planejamento de RH e gestão de pessoas

---

## 🔍 Duas Abordagens Disponíveis

O projeto oferece duas metodologias complementares de análise:

### 📊 Abordagem 1: Presença Mensal (`query.sql`)

**Como funciona**: Analisa a presença mensal dos profissionais através dos registros de competência (mês/ano). Considera que um profissional saiu se ficou ausente por mais de 2 meses consecutivos.

**Quando usar**:
- ✅ Para detectar ausências prolongadas ou informais
- ✅ Para análise de dados recentes (2024 em diante)
- ✅ Quando quiser incluir Agentes de Saúde na análise
- ✅ Para capturar rotatividade baseada em presença efetiva

**Profissionais analisados**: Médicos, Enfermeiros e Agentes de Saúde

### 📅 Abordagem 2: Datas de RH (`query_baseada_datas.sql`) ⭐ **Recomendada**

**Como funciona**: Utiliza as datas formais de entrada e desligamento registradas pelo RH. Um profissional é considerado como "saída" apenas quando possui data de desligamento preenchida.

**Quando usar**:
- ✅ Para relatórios oficiais e formais de RH
- ✅ Para análise histórica completa (todos os anos disponíveis)
- ✅ Quando precisar de dados baseados em registros formais
- ✅ Para identificar múltiplos vínculos de um mesmo profissional

**Profissionais analisados**: Médicos e Enfermeiros

---

## 📊 Métricas Calculadas

Ambas as abordagens fornecem as seguintes métricas:

| Métrica | Descrição |
|---------|-----------|
| **Total de Profissionais** | Quantidade única de profissionais por estabelecimento |
| **Quantidade de Saídas** | Número de profissionais que deixaram o estabelecimento |
| **% de Rotatividade** | Percentual de rotatividade (saídas ÷ total × 100) |
| **Média de Permanência** | Tempo médio (em meses) de permanência dos profissionais que saíram |

### Exemplo de Saída

```
┌──────────────────────────────────┬──────────────────┬────────────────────┬─────────────┬──────────────────┬────────────────────┐
│ Estabelecimento                  │ Tipo Profissional│ Total Profissionais│ Saídas      │ % Rotatividade   │ Média Permanência  │
├──────────────────────────────────┼──────────────────┼────────────────────┼─────────────┼──────────────────┼────────────────────┤
│ -- TOTAL DA REDE (MÉDIA GERAL) --│ Médico           │ 1250               │ 320         │ 25.60            │ 18.3 meses         │
│ -- TOTAL DA REDE (MÉDIA GERAL) --│ Enfermeiro       │ 2100               │ 450         │ 21.43            │ 22.7 meses         │
│ HOSPITAL MUNICIPAL SOUZA AGUIAR  │ Médico           │ 85                 │ 28          │ 32.94            │ 15.2 meses         │
│ CF RINALDO DE LAMARE             │ Enfermeiro       │ 42                 │ 12          │ 28.57            │ 19.8 meses         │
└──────────────────────────────────┴──────────────────┴────────────────────┴─────────────┴──────────────────┴────────────────────┘
```

---

## 🚀 Como Usar

### Pré-requisitos

- Acesso ao Google BigQuery
- Permissões de leitura na tabela `rj-sms.saude_cnes.profissional_sus_rio_historico`

### Executando as Análises

#### Opção 1: Usar a Query Recomendada (Datas de RH)

1. Abra o [Google BigQuery Console](https://console.cloud.google.com/bigquery)
2. Copie o conteúdo do arquivo `query_baseada_datas.sql`
3. Cole no editor de queries do BigQuery
4. Clique em "Executar" (RUN)

#### Opção 2: Usar a Query Original (Presença Mensal)

1. Abra o [Google BigQuery Console](https://console.cloud.google.com/bigquery)
2. Copie o conteúdo do arquivo `query.sql`
3. Cole no editor de queries do BigQuery
4. Clique em "Executar" (RUN)

### 💡 Dica: Teste Antes de Executar Completo

Para queries grandes, é recomendado testar primeiro com uma amostra:

```sql
-- Adicione esta linha no final da query antes do ORDER BY
LIMIT 100
```

---

## 🔧 Personalizações Comuns

### Filtrar por Área Programática Específica

**Para `query_baseada_datas.sql`**:
```sql
-- Na seção vinculos_unicos, adicione:
WHERE estabelecimento_sms_indicador = 1
  AND estabelecimento_ap = '1.0'  -- Substitua pelo código da AP desejada
```

**Para `query.sql`**:
```sql
-- Na seção dados_base, adicione:
WHERE ano_competencia >= 2024
  AND estabelecimento_sms_indicador = 1
  AND estabelecimento_ap = '1.0'  -- Substitua pelo código da AP desejada
```

### Analisar Período Específico

**Para `query_baseada_datas.sql`**:
```sql
-- Na seção vinculos_unicos, adicione:
AND data_entrada_profissional >= '2023-01-01'
AND (data_desligamento_profissional IS NULL OR data_desligamento_profissional <= '2024-12-31')
```

**Para `query.sql`**:
```sql
-- Altere a linha:
WHERE ano_competencia >= 2024  -- Para o ano desejado
```

### Incluir Outras Categorias Profissionais

**Para `query_baseada_datas.sql`**:
```sql
-- Na seção vinculos_unicos, edite o CASE:
CASE
    WHEN UPPER(cbo) LIKE '%MEDICO%' OR UPPER(cbo) LIKE '%MÉDICO%' THEN 'Médico'
    WHEN UPPER(cbo) LIKE '%ENFERMEIRO%' THEN 'Enfermeiro'
    WHEN UPPER(cbo) LIKE '%TECNICO%ENFERMAGEM%' THEN 'Técnico de Enfermagem'  -- Novo
    WHEN UPPER(cbo) LIKE '%DENTISTA%' THEN 'Dentista'  -- Novo
END AS tipo_profissional
```

---

## 📈 Interpretando os Resultados

### Taxa de Rotatividade

- **< 15%**: Rotatividade baixa - equipe estável
- **15% - 25%**: Rotatividade moderada - dentro da média
- **25% - 40%**: Rotatividade alta - atenção necessária
- **> 40%**: Rotatividade muito alta - investigação recomendada

### Tempo Médio de Permanência

- **< 12 meses**: Permanência curta - possíveis problemas de retenção
- **12 - 24 meses**: Permanência média
- **24 - 48 meses**: Boa permanência
- **> 48 meses**: Excelente retenção de profissionais

---

## ❓ Perguntas Frequentes

### Qual a diferença entre as duas queries?

- **`query.sql`**: Analisa presença mensal e tolera ausências de até 2 meses. Mais sensível a ausências temporárias.
- **`query_baseada_datas.sql`**: Usa registros formais de RH (entrada/desligamento). Mais precisa para relatórios oficiais.

### Por que os resultados podem divergir entre as duas queries?

As metodologias são diferentes:
- A query original pode capturar ausências informais ou temporárias
- A query baseada em datas captura apenas desligamentos formalmente registrados

### Posso exportar os resultados?

Sim! No BigQuery, após executar a query:
1. Clique em "SAVE RESULTS"
2. Escolha o formato: CSV, JSON, ou Google Sheets
3. Faça o download ou salve na sua Google Drive

### Como agendar execução periódica?

No BigQuery:
1. Clique em "SCHEDULE" após executar a query
2. Configure a frequência (diária, semanal, mensal)
3. Defina destino dos resultados (tabela BigQuery)

---

## 📁 Estrutura do Repositório

```
.
├── README.md                    # Este arquivo
├── CLAUDE.md                    # Documentação técnica para desenvolvimento
├── query.sql                    # Query original (presença mensal)
├── query_baseada_datas.sql      # Query recomendada (datas de RH)
└── schema.sql                   # Documentação do schema da tabela
```

---

## 🤝 Contribuindo

### Reportar Problemas

Encontrou algum problema ou tem sugestões? Abra uma issue descrevendo:
- O que você esperava que acontecesse
- O que realmente aconteceu
- Passos para reproduzir (se aplicável)

### Sugerir Melhorias

Sugestões de novas análises ou melhorias são bem-vindas!

---

## 📞 Suporte

Para dúvidas ou suporte:
- Consulte a [documentação técnica](CLAUDE.md) para detalhes de implementação
- Revise a seção de [troubleshooting](CLAUDE.md#troubleshooting-comum) no CLAUDE.md

---

## 📄 Licença

Este projeto utiliza dados públicos do CNES/DATASUS e está disponível para uso interno da Secretaria Municipal de Saúde do Rio de Janeiro.

---

## 🔄 Última Atualização

**Versão**: 2.0
**Data**: Janeiro 2026
**Principais mudanças**: Adição da abordagem baseada em datas de RH (query_baseada_datas.sql)

---

**Desenvolvido para auxiliar a gestão de pessoas da Secretaria Municipal de Saúde do Rio de Janeiro** 🏥
