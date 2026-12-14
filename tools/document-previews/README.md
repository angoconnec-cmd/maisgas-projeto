# Pré-visualização de documentos do +Gás (protótipo isolado)

O painel não deve abrir ou descarregar os originais. Um trabalhador separado
transforma cada página do PDF (ou imagem) em PNG sem metadados. Este protótipo
é apenas o conversor; não está ligado à produção.

## Contrato
- Entrada por stdin, tamanho máximo de 5 MiB, JPEG, PNG ou PDF, até 8 páginas.
- Saída numa pasta nova e vazia; usar só após código de saída zero.
- Não disponibilizar a pasta de saída por HTTP nem publicar ficheiros durante a conversão.
- Se falhar, o estado no painel é «Não foi possível gerar a pré-visualização»,
  sem botão para o original. O entregador pode voltar a enviar o documento.
- A aprovação deve exigir pré-visualizações prontas dos documentos obrigatórios.

## Ligações de produção ainda por validar
1. Manter o formulário, mas tratar os originais como quarentena. Só o serviço
   de ingestão lê originais. O administrador não recebe um URL para o original.
   Retirar o acesso aos caminhos de documentos sem cortar fotos de entrega.
2. O serviço de ingestão entrega os bytes a um trabalhador descartável por
   documento, sem dados de outras tarefas, credenciais, acesso à rede nem
   volumes partilhados. Impor CPU, memória, processos, tempo e disco no executor.
   O executável não cria o isolamento sozinho.
3. Se o executor terminar com sucesso, publicar só as páginas PNG numa área
   privada separada que entregadores não podem escrever. Associar ao identificador
   e à versão do original, para não mostrar páginas antigas após substituição.
4. O painel lê a lista de páginas só para administradores com segundo factor,
   usa links curtos apenas para a pasta de pré-visualização e nunca abre PDF.
   Registar falhas sem guardar conteúdos ou links assinados em logs.
5. Em teste com utilizadores fictícios: confirmar que os documentos continuam
   a poder ser enviados, a cópia abre, o original não é acessível a um
   administrador normal e uma falha não publica imagens incompletas.
   Processar a fila de documentos antigos antes de desligar o acesso anterior,
   sem apagar os originais. Não activar sem o trabalhador verificado e um
   caminho de reversão.

## Teste local
`python -m unittest -v` usa PDFs e imagens sintéticos. Necessita Pillow,
ReportLab e os binários Poppler do sistema (pdfinfo/pdftoppm).
Não testar com dados pessoais, nem considerar os testes locais como prova
de isolamento de produção.

## Worker para ligar à área privada

O worker coordena a leitura do original e a publicação das imagens, e lança
o conversor, sem chaves, num contentor gVisor desprovido de rede. A conta de
serviço fica fora do contentor. Uma falha de renderização ou de upload não
regista páginas. Uma versão substituída não fica visível no painel.
Não iniciar executores concorrentes.

É preciso um anfitrião autorizado com Docker e runtime gVisor (runsc), a imagem
validada e fixada pelo digest, e a chave de serviço configurada como segredo
do anfitrião (nunca no browser, no Git ou enviada por mensagem). Testar
primeiro com documentos fictícios, incluindo uma substituição e a recusa
de acesso ao original. Antes de manter um agendamento, configurar alertas
para falhas da fila e uma política de limpeza e retentativas. Não há fallback
para executar a conversão fora do isolamento.
