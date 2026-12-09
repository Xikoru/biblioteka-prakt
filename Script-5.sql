-- библиотека хранит каталог изданий, одно издание может иметь несколько авторов 
-- а один автор может написать нессколько изданий 

-- для каждого издания библиотека хранит отдельные физические экземпляры с инвентарными номерами 
-- издание может присутствовать в каталоге даже если доступных экземпляров нет
create table Publication (
publition_id serial primary key,
publication_name varchar(300) not null,
isbn varchar(17) unique,
publisher varchar(200)
);

create table Author (
author_id serial primary key,
last_name   varchar(60) not null,
first_name  varchar(60),
middle_name varchar(60)
);

CREATE TABLE Publication_Author (
publication_id int not null references Publication(publition_id) on delete cascade,
author_id int not null references  Author(author_id) on delete restrict,
author_order int not null default 1 check (author_order > 0),
primary key (publication_id, author_id)
);

-- физ экз (издание, автор, инвентарный номер, кто взял, срок, возврат ээээээ хз что еще)
create table Book (
book_id serial primary key,
publication_id int not null references Publication(publition_id) on delete restrict,
invent_id varchar(30) not null unique,
acquired_on date not null default current_date,
book_status varchar(20) not null default 'available' check (book_status in ('available', 'lost', 'written_off', 'repair'))
);

-- Записанный в библитеку читатель может взять несколько книг а один экземпляр выдается многократно
-- но только одному читателю одновременно 
create table Reader (
reader_id serial primary key,
card_no varchar(20) not null unique,
last_name varchar(60) not null,
first_name varchar(60) not null,
middle_name varchar(60),
phone varchar(20),
email varchar(120),
registered_on date not null default current_date,
is_active boolean not null default true
);



-- (дата взятия, срок храниения, дата возвртат )
create table Deadlines (
deadlines_id serial primary key,
book_id int not null references Book(book_id) on delete restrict,
reader_id int not null references Reader(reader_id) on delete restrict,
open_issuance date not null default current_date,
due_date date not null,
closed_issue date,
renew_count int not null default 0 check (renew_count >= 0),
constraint deadlines_dates_order  check (due_date >= open_issuance),
constraint deadlines_return_valid check (closed_issue is null or closed_issue >= open_issuance)
);


