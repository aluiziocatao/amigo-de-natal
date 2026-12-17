-- Apaga só o sorteio de teste chamado "Teste" que usei para conferir o sistema.
delete from public.participantes where evento_id in (select id from public.eventos where nome = 'Teste') and responsavel_id is not null;
delete from public.eventos where nome = 'Teste';
