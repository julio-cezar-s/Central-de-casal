# Central de Casal

Aplicação web para acompanhamento compartilhado do ciclo, saúde e bem-estar, intimidade e atividades do casal.

## Estrutura atual

```text
Central-de-casal/
├── css/
│   └── style.css
├── js/
│   └── script.js
├── index.html
└── README.md
```

## Tecnologias

- HTML5
- CSS3
- JavaScript puro (Vanilla JS)
- Armazenamento local do navegador (`localStorage`)

## Como executar

Abra o arquivo `index.html` em um navegador ou publique o repositório em um serviço de hospedagem estática.

## Estado atual

A aplicação ainda utiliza armazenamento local no aparelho. A sincronização entre participantes e a integração com Supabase fazem parte de etapas futuras e ainda não estão implementadas.

## Organização e evolução

Os arquivos de estilos e scripts ficam separados em suas respectivas pastas. A próxima etapa de organização será dividir o JavaScript e o CSS em módulos menores, preservando as funcionalidades existentes e verificando as dependências antes de cada alteração.

## Cuidados com os dados

Os dados atuais são armazenados no navegador/dispositivo. Limpar os dados do navegador ou desinstalar o aplicativo pode removê-los. Faça cópias de segurança antes de mudanças ou migrações.
