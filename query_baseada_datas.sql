WITH
-- 1. Definição da tabela base
tabela AS (
    SELECT * FROM `rj-sms.saude_cnes.profissional_sus_rio_historico`
),

-- 2. Identificação de Vínculos Únicos com Cálculo de Permanência
vinculos_unicos AS (
    SELECT DISTINCT
        estabelecimento_nome_fantasia,
        cpf,

        -- Categorização de profissionais (apenas Médico e Enfermeiro)
        CASE
            WHEN UPPER(cbo) LIKE '%MEDICO%' OR UPPER(cbo) LIKE '%MÉDICO%' THEN 'Médico'
            WHEN UPPER(cbo) LIKE '%ENFERMEIRO%' THEN 'Enfermeiro'
        END AS tipo_profissional,

        -- Datas de entrada e saída do vínculo
        data_entrada_profissional,
        data_desligamento_profissional,

        -- Cálculo de permanência em meses (apenas para quem tem desligamento)
        CASE
            WHEN data_desligamento_profissional IS NOT NULL THEN
                DATE_DIFF(data_desligamento_profissional, data_entrada_profissional, MONTH) + 1
            ELSE NULL
        END AS meses_permanencia,

        -- Indicativo de saída: 1 se tem data de desligamento, 0 se ainda está ativo
        CASE
            WHEN data_desligamento_profissional IS NOT NULL THEN 1
            ELSE 0
        END AS indicativo_saida

    FROM tabela
    WHERE
        -- Filtro: apenas estabelecimentos da rede municipal
        estabelecimento_sms_indicador = 1

        -- Filtro: apenas Médicos e Enfermeiros
        AND (UPPER(cbo) LIKE '%MEDICO%' OR UPPER(cbo) LIKE '%MÉDICO%' OR UPPER(cbo) LIKE '%ENFERMEIRO%')

        -- Filtro: apenas registros com data de entrada válida
        AND data_entrada_profissional IS NOT NULL

        -- Validação: data de desligamento não pode ser anterior à entrada
        AND (data_desligamento_profissional IS NULL OR data_desligamento_profissional >= data_entrada_profissional)
),

-- 3. Análise por Profissional Individual
analise_profissional AS (
    SELECT
        estabelecimento_nome_fantasia,
        tipo_profissional,
        cpf,

        -- Total de vínculos do profissional nesta unidade
        COUNT(*) AS total_vinculos,

        -- Total de saídas confirmadas (vínculos com desligamento)
        SUM(indicativo_saida) AS total_saidas,

        -- Média de meses de permanência (apenas para vínculos com desligamento)
        AVG(CASE WHEN indicativo_saida = 1 THEN meses_permanencia END) AS media_meses_permanencia

    FROM vinculos_unicos
    GROUP BY estabelecimento_nome_fantasia, tipo_profissional, cpf
),

-- 4. Consolidação por Unidade de Saúde
metricas_por_unidade AS (
    SELECT
        estabelecimento_nome_fantasia,
        tipo_profissional,

        -- Total de profissionais únicos na unidade
        COUNT(cpf) AS total_profissionais,

        -- Total de saídas consolidadas
        SUM(total_saidas) AS qtd_saidas_consolidada,

        -- Média de permanência para profissionais que saíram
        AVG(CASE WHEN total_saidas > 0 THEN media_meses_permanencia END) AS media_meses_permanencia

    FROM analise_profissional
    GROUP BY estabelecimento_nome_fantasia, tipo_profissional
),

-- 5. Consolidação TOTAL (Média Geral da Rede)
metricas_total_rede AS (
    SELECT
        '-- TOTAL DA REDE (MÉDIA GERAL) --' AS estabelecimento_nome_fantasia,
        tipo_profissional,

        -- Total de profissionais únicos na rede
        COUNT(cpf) AS total_profissionais,

        -- Total de saídas consolidadas na rede
        SUM(total_saidas) AS qtd_saidas_consolidada,

        -- Média de permanência na rede
        AVG(CASE WHEN total_saidas > 0 THEN media_meses_permanencia END) AS media_meses_permanencia

    FROM analise_profissional
    GROUP BY tipo_profissional -- Agrupa apenas por tipo de profissional
)

-- 6. Resultado Final: União de Unidades + Total da Rede
SELECT
    estabelecimento_nome_fantasia,
    tipo_profissional,
    total_profissionais,
    qtd_saidas_consolidada,

    -- Percentual de Rotatividade
    ROUND(100.0 * qtd_saidas_consolidada / NULLIF(total_profissionais, 0), 2) AS pct_rotatividade_ajustada,

    -- Média de Meses de Permanência
    ROUND(media_meses_permanencia, 1) AS media_meses_permanencia,

    -- Mantém segunda coluna para compatibilidade (mesmo valor da anterior)
    ROUND(media_meses_permanencia, 1) AS media_meses_permanencia_real

FROM (
    -- União das métricas por unidade com o total da rede
    SELECT * FROM metricas_por_unidade
    UNION ALL
    SELECT * FROM metricas_total_rede
) subquery

ORDER BY
    -- Ordenação: Total da rede primeiro, depois unidades por rotatividade decrescente
    CASE WHEN estabelecimento_nome_fantasia LIKE '%TOTAL%' THEN 0 ELSE 1 END,
    pct_rotatividade_ajustada DESC;
