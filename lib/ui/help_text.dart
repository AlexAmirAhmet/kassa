// Инструкция внутри приложения: у каждой роли своя. Строки: «## » — заголовок, «- » — пункт, остальное — абзац.

const kHelp = <String, Map<String, String>>{
  'ru': {
    'invite': r'''## Как подключить нового человека
- Ещё → Права доступа → нажмите на человека → «Пригласить по ссылке» → «Поделиться». Он получит ссылку на приложение и код приглашения.
- Человек открывает ссылку, скачивает Vault, открывает его и нажимает «У меня приглашение».
- В поле «Код приглашения» он вписывает код из сообщения: 8 знаков с буквами. Не в поле из 6 цифр!
- В «Придумайте код входа» и «Повторите код» он дважды пишет СВОЙ код из 6 цифр. Это не код телефона, его никому не говорят.
- Нажимает «Войти по приглашению». Дальше он входит своим логином и этим кодом.
## Частые ошибки
- Ввели код приглашения в обычный вход («Логин» / «Код»): нажмите «У меня приглашение».
- Вставилось только 4 знака: код вставили в поле из 6 цифр. Перейдите в поле «Код приглашения».
- Не появляются буквы: нажмите «Назад», чтобы закрыть клавиатуру, снова нажмите на поле или переключите раскладку.
- Код просрочен (48 часов) или уже использован: «Отозвать» и выдайте новое приглашение.
- Язык экрана входа меняется кнопками сверху.''',
    'all': r'''## Для всех
Vault — учёт наличных главного сейфа. Каждое движение денег записывается сразу, с телефона.
- Вход по отпечатку пальца или лицу. Спрашивается только после полного закрытия приложения. Запасной PIN: Ещё → Вход в приложение.
- Язык: Ещё → Язык. Тема: Ещё → Тема (тёмная или светлая).
- Обновления: когда выходит новая версия, Vault сам покажет окно «Доступна версия» → «Обновить». Данные сохраняются.
- Без интернета операции и фото чеков копятся в телефоне и уходят сами, когда появится связь.
- Записи не удаляются. Ошибку исправляют через «Исправить ошибку» или «Запросить исправление».
- Код входа никому не передавайте и не пишите в чат.
- Вопрос или ошибка в приложении: Ещё → Обращение к администратору.
- Связь (вкладка внизу): CEO, финансовый менеджер и администратор — кто онлайн (● онлайн — зелёным), звонок кнопкой «1» или «2», чат в WhatsApp или Telegram, imo. Это ваша записная книжка: «+» и правка у каждого человека, номера видите только вы, они хранятся в вашем аккаунте и не пропадут при смене телефона. Сначала там номера, которые внёс администратор.''',
    'employee': r'''## Сотрудник
На главной — «Мой долг», «Подотчёт» и две кнопки: «Диктофон» и «Записать». Пока заявку не подтвердили, она «ждёт подтверждения».
- «Записать» → «Из кассы» (зачем берёте): «Расходы компании» — «Чек сейчас» сразу расход компании, «Чек потом» — подотчёт, висит на вас до отчёта; «На обмен»; «Для другого»; «Зарплата»; «Себе в долг» (сумма и срок возврата).
- «Записать» → «В кассу» (откуда деньги): «Выручка», «С обмена», «Остаток с работы» (выберите расход — сумма подставится сама), «Возвращаю свой долг», «Другое».
- «Из кассы» → «Для другого»: «CEO и семья» — без долга. Для любого другого человека впишите имя и нажмите галочку: деньги висят на вас, пока не отчитаетесь.
- Сумма: валюта справа в том же поле, свайп по ней вверх или вниз меняет её ровно на одну: ман → $ → ₽ → €.
- Везде есть «Контекст» и «+ пункт»: что купили и почём. Если сдачу принесли сразу со списком — под суммой покупок нажмите «Вернули сразу», расход закроется одной записью. Серая стрелка у записи открывает связанную операцию (расход ↔ возврат, исправление, обмен).
- Отчёт по подотчёту: нажмите плитку «Подотчёт» → сколько потратили по чеку и сколько вернули. Без фото чека отчёт не сохранится.
- «Зарплата»: ЗП из сейфа засчитывается в оклад месяца. Всё, что сверх оклада, станет личным долгом.
- Валюта в формах — манат или доллар.
- «Из кассы» → «На обмен»: деньги висят на вас, пока не вернёте обменянное: «В кассу» → «С обмена». Курс сделки посчитается сам; если он сильно отличается от курса терминала, менеджер увидит это при подтверждении.
- «Мои заявки»: те же кнопки «В кассу» и «Из кассы», ниже список — дата, время, сумма. Нажмите строку — подробности.
## Диктофон
Нет времени заполнять поля — «Диктофон» → микрофон, наговорите до 15 секунд (до 5 записей), выберите «Из кассы» или «В кассу», введите сумму → «Отправить». Заявка уйдёт как «не оформлено», сумма сразу учтётся. Запись остаётся только в вашем телефоне. Позже нажмите «Дооформить».
## Статусы и лимит
- «ждёт подтверждения» — финансовый менеджер ещё не проверил.
- «на уточнении» — есть вопрос: прочитайте, нажмите «Исправить» и отправьте снова.
- «подтверждено» — всё учтено.
- Лимит в долларах задаёт CEO: сколько вы можете держать у себя без согласия (личный долг и подотчёт). Сверх лимита нужно согласие финансового менеджера.
- Если для вас взяли деньги, на главной появится карточка: нажмите «Подтверждаю: получил».
## Ошиблись
- В неподтверждённой заявке — откройте её → «Отменить мою заявку».
- В подтверждённой — откройте её → «Запросить исправление» и напишите, что не так.''',
    'treasurer': r'''## Финансовый менеджер
Вы ведёте учёт сейфа: подтверждаете заявки, записываете движения и отчитываетесь CEO. Ваши записи подтверждаются сразу. Свои личные деньги записывайте в пространстве «Сотрудник» (переключатель вверху).
## Начало (один раз)
- Главная → «Ввести остаток в сейфе»: пересчитайте наличные по каждой валюте. Уже записанные операции учтутся сами.
- Ещё → Курсы валют: курс маната и других валют к доллару. Действует последний: курс дня или курс обмена.
- Ещё → Начальные долги: кто сколько должен по старому учёту. Остаток сейфа не меняется.
## Каждый день
- Главная: доллары (зелёные) и манаты (синие) — факт, что лежит в сейфе. Оранжевая «≈ сумма в $» — расчётная, по учётному курсу CEO. Курс дня («1 $ = …») вписывайте в любое время — он для обменов и подсказок; жёлтая рамка — курсу больше 4 часов, скачок больше 5 % приложение переспросит.
- Главная: сумма в сейфе в $, справа курс «1 $ = …». Утром нажмите на курс и впишите курс дня — общая сумма пересчитается. Жёлтая рамка — сегодня курс ещё не вписан.
- «Касса»: «В кассу» (выручка, с обмена, остаток, возврат долга, от CEO, из другой кассы, займ, другое), «Из кассы» (расходы компании, на обмен, вернуть долг компании, для другого, зарплата, себе в долг), «Обмен», «Зарплата» и ниже «Займ в кассу». В формах «Записываю за»: себя или другого человека — начните писать имя и выберите.
- Заявки: сверху «Сводка» — ждут подтверждения, просрочки, подотчёт без отчёта, остаток расхода, ЗП без оклада, пересчёт, долг компании CEO. Ниже заявки: «Подтвердить» или «На уточнение» с вопросом. «Не оформлено» → «Напомнить оформить».
- Ещё → Пересчёт сейфа: введите факт и сверьте с расчётом.
- Журнал (вкладка внизу): сверху переключатель «Люди | Журнал». Журнал — поиск и фильтры, записи по дням, короткая строка «имя · время · сумма»; нажмите — цель, комментарий, статус, ещё раз — полная карточка. «Люди» — кто сколько должен; нажмите — личный долг, подотчёт, лимит и его записи.
## Люди
Ещё → Пользователи: добавьте человека (имя, должность) и нажмите «Пригласить по ссылке» — он получит ссылку и код. Новый человек всегда «Сотрудник», права выбирает администратор. Можно менять имя и должность, отключать и включать.
## Зарплата
ЗП засчитывается в оклад месяца, который задаёт CEO. Если выдаёте больше оклада, разница автоматически записывается как личный долг человека и входит в его лимит.
## Исправление ошибок
Подтверждённая запись не переписывается. Откройте её → «Исправить ошибку»:
- «Исправить данные» — форма с данными записи, укажите причину;
- «Операции не было» — только сторно.
В журнале останутся исходная запись «исправлено», сторно и новая запись. Если запись уже в отчёте CEO или в утверждённом Excel, исправление вступит после «да» CEO, Excel за период соберётся как «версия 2». Просьбы сотрудников — Заявки → «Исправления».
## Отчёты
- Ещё → Отчёт CEO: период, комментарий → «Отправить CEO».
- Ещё → Отчёты Excel: в конце периода сервер собирает отчёт сам — проверьте и утвердите, после этого его видит CEO. Можно выгрузить за любые даты. «Поделиться» — в любой мессенджер.
- «Архив до Vault» — старые файлы учёта, в остаток не входят.
## Займ в кассу
- Главная → «Займ в кассу» → «Новый займ»: у кого заняли и кто договорился (вписываете сами), сумма в ман или $, срок («Без срока» или «До даты»), как возвращать (в той же валюте или в другой по курсу дня), контекст, фото расписки. Деньги приходят в сейф.
- Нажмите на займ: «Вернуть часть» (сколько угодно раз) или «Вернуть всё». Сумма уходит из сейфа, остаток пересчитывается, при нуле займ закрывается сам. Срок прошёл — жёлтым.
- Сколько компания должна по займам — в «Заявки» → «Сводка» и в окне «Займ в кассу». В Excel займы и возвраты — отдельными строками и листом «Займы».''',
    'ceo': r'''## CEO
Вся картина сейфа — на вкладке «Обзор». Подтверждать заявки не нужно: это делает финансовый менеджер. Свои личные деньги — в пространстве «Сотрудник».
## Обзор
- Круг: что лежит в сейфе по валютам, всё в $. Нажмите на сектор — сумма и доля. Валюта без курса показана отдельно.
- Три цифры: «Должны сейфу», «Компания должна вам», «Ждут подтверждения». Нажмите — кто именно.
- «Долги компании» → «Займы: компания должна»: займы в кассу и сколько осталось вернуть. Срок прошёл — в «Требует внимания».
- «Требует внимания»: новый отчёт, просрочки, расхождения, новые люди, исправления после отчёта.
- Графики: остаток за 30 дней и движение по дням недели.
## Что делаете вы
- Отчёты финансового менеджера: «Требует внимания» → «Новый отчёт» или вкладка «Отчёты». Excel и архив — «Архив Excel» → «Скачать» или «Поделиться».
- Ещё → Лимиты → нажмите на человека: лимит в $ и оклад в месяц. ЗП сверх оклада становится долгом человека и входит в лимит.
- Пространство «Сотрудник» → «Записать»: «В кассу» — вклад (без возврата), инвестиция, в долг компании, выручка, другое; «Из кассы» — расходы компании, на обмен, вернуть долг компании, для другого, зарплата, себе (без возврата).
- Исправление после отчёта: в карточке видно «было / стало / причина» → «Утвердить» или «Отклонить». После «Утвердить» Excel за период пересобирается как «версия 2», старая версия остаётся в архиве.
- Новые люди: «Требует внимания» → «Новые люди», если администратор включил утверждение CEO.
- Ещё → Учётный курс: по нему считается расчётная (оранжевая) сумма в $. Курс дня менеджера на неё не влияет — сумма меняется только от движения денег или когда вы меняете учётный курс. В обзоре видно, как менялся курс дня.''',
    'admin': r'''## Администратор
- Вкладка «Люди»: список со статусом — онлайн или когда был на связи.
- Ещё → Права доступа: права (Сотрудник, Финансовый менеджер, CEO, Администратор) выбираете только вы. В карточке человека: имя, должность, права, статус, «Пригласить по ссылке», «Выдать вход». Новых сотрудников добавляет финансовый менеджер.
- Связь: номера, которые вносите вы, — стартовые для всех. Каждый может поменять их у себя в своей записной книжке, и тогда ваши правки у него уже не меняются.
- Обращения: вопросы и ошибки от всех. Ответ увидит автор.
- Сервер: связь, синхронизация, настройка «Новых людей утверждает CEO», сброс тестовых данных (только в тестовый период).
- Ещё → Режим проверки: приложение глазами другого человека; каждое действие записывается как ваше. Войти — двойной тап по человеку (строка подсветится, внизу «Вы вошли как …»). В режиме проверки под именем серым «режим проверки», выйти — двойной тап по кнопке «↩ ваше имя» вверху.''',
  },
  'tk': {
    'invite': r'''## Täze adamy nädip birikdirmeli
- Ýene → Elýeterlilik hukuklary → adama basyň → «Salgy arkaly çagyr» → «Paýlaş». Ol programmanyň salgysyny we çakylyk koduny alar.
- Adam salgyny açýar, Vault-y ýükleýär, açýar we «Mende çakylyk bar» basýar.
- «Çakylyk kody» meýdançasyna habardaky kody ýazýar: harply 8 belgi. 6 sanly meýdança däl!
- «Giriş koduny oýlap tapyň» we «Kody gaýtalaň» meýdançalaryna ÖZ 6 sanly koduny iki gezek ýazýar. Bu telefonyň kody däl, ony hiç kime aýtmaýarlar.
- «Çakylyk bilen gir» basýar. Soňra öz logini we şu kod bilen girýär.
## Ýygy ýalňyşlar
- Çakylyk kodyny adaty girişe («Login» / «Kod») ýazdylar: «Mende çakylyk bar» basyň.
- Diňe 4 belgi goýuldy: kody 6 sanly meýdança goýdular. «Çakylyk kody» meýdançasyna geçiň.
- Harplar çykmaýar: klawiaturany ýapmak üçin «Yza» basyň, meýdança täzeden basyň ýa-da dili çalşyň.
- Kodyň möhleti geçdi (48 sagat) ýa-da eýýäm ulanyldy: «Yzyna al» we täze çakylyk beriň.
- Giriş ekranynyň dili ýokardaky düwmeler bilen üýtgeýär.''',
    'all': r'''## Hemmeler üçin
Vault — baş seýfdäki nagt pulyň hasaby. Pulyň her hereketi şol bada telefondan ýazylýar.
- Giriş barmak yzy ýa-da ýüz bilen. Diňe programma doly ýapylandan soň soralýar. Ätiýaçlyk PIN: Ýene → Programma giriş.
- Dil: Ýene → Dil. Tema: Ýene → Tema (garaňky ýa-da ýagty).
- Täzelenmeler: täze wersiýa çykanda Vault özi «Wersiýa elýeterli» penjiresini görkezer → «Täzele». Maglumatlar saklanýar.
- Internet bolmasa, amallar we çek suratlary telefonda toplanýar we aragatnaşyk bolanda özi gidýär.
- Ýazgylar pozulmaýar. Ýalňyşlyk «Ýalňyşlygy düzet» ýa-da «Düzediş sora» arkaly düzedilýär.
- Giriş koduňyzy hiç kime bermäň we çata ýazmaň.
- Sorag ýa-da programmadaky ýalňyşlyk: Ýene → Administratora ýüzlenme.
- Habarlaşmak (aşakdaky bölüm): CEO, maliýe menejeri we administrator — kim onlaýn (● onlaýn — ýaşyl), «1» ýa-da «2» düwmesi bilen jaň, WhatsApp ýa-da Telegram-da söhbetdeşlik, imo. Bu siziň belgiler kitabyňyz: her adamyň ýanynda «+» we üýtgetmek bar, belgileri diňe siz görýärsiňiz, olar hasabyňyzda saklanýar we telefon çalşanyňyzda ýitmeýär. Ilki administratoryň giren belgileri durýar.''',
    'employee': r'''## Işgär
Baş sahypada — «Meniň bergim», «Hasabat puly» we iki düwme: «Diktofon» we «Ýaz». Haýyş tassyklanýança «tassyklanmagyna garaşýar».
- «Ýaz» → «Kassadan» (näme üçin alýarsyňyz): «Kompaniýanyň çykdajylary» — «Çek häzir» şol bada kompaniýanyň çykdajysy, «Çek soňra» — hasabata çenli siziň üstüňizde; «Çalyşmaga»; «Başga biri üçin»; «Aýlyk»; «Özüme karz» (mukdar we gaýtarmak möhleti).
- «Ýaz» → «Kassa» (pul nireden): «Girdeji», «Çalyşmakdan», «Işden galyndy» (çykdajyny saýlaň — mukdar özi goýlar), «Öz bergimi gaýtarýaryn», «Başga».
- «Kassadan» → «Başga biri üçin»: «CEO we maşgalasy» — bergisiz. Islendik başga adam üçin adyny ýazyň we belligi basyň: hasabat berýänçäňiz pul siziň üstüňizde durýar.
- Mukdar: walýuta şol meýdançanyň sagynda, ony ýokary ýa-da aşak süýşürseňiz takyk bir gezek üýtgeýär: manat → $ → ₽ → €.
- Hemme ýerde «Kontekst» we «+ bölüm» bar: näme satyn alyndy we näçä. Galyndyny sanaw bilen bile getiren bolsalar — satyn alnanlaryň jeminiň aşagynda «Şol bada gaýtardy» basyň, çykdajy bir ýazgy bilen ýapylar. Ýazgynyň ýanyndaky çal ok bagly amaly açýar (çykdajy ↔ gaýtarym, düzediş, çalyşmak).
- Hasabat puly boýunça hasabat: «Hasabat puly» plitkasyna basyň → çek boýunça näçe harçlandy we näçe gaýtaryldy. Çegiň suraty bolmasa hasabat ýazylmaz.
- «Aýlyk»: seýfden alnan aýlyk aýyň aýlyk mukdaryna goşulýar. Artygy şahsy bergi bolar.
- Formalarda walýuta — manat ýa-da dollar.
- «Kassadan» → «Çalyşmaga»: çalşylany gaýtarýançaňyz pul siziň üstüňizde: «Kassa» → «Çalyşmakdan». Ylalaşygyň hümmeti özi hasaplanar; terminalyň hümmetinden ep-esli tapawutlansa, menejer tassyklanda görer.
- «Meniň haýyşlarym»: şol «Kassa» we «Kassadan» düwmeleri, aşakda sanaw — sene, wagt, mukdar. Setire basyň — jikme-jiklikler.
## Diktofon
Meýdançalary doldurmaga wagt ýok bolsa — «Diktofon» → mikrofon, 15 sekunda çenli aýdyň (5 ýazga çenli), «Kassadan» ýa-da «Kassa» saýlaň, mukdary giriziň → «Iber». Haýyş «doly resmileşdirilmedi» bolup gider, mukdar şol bada hasaba alnar. Ýazgy diňe siziň telefonyňyzda galýar. Soňra «Doly resmileşdir» basyň.
## Ýagdaýlar we limit
- «tassyklanmagyna garaşýar» — maliýe menejeri entek barlamady.
- «düşündiriş gerek» — sorag bar: okaň, «Düzet» basyň we täzeden iberiň.
- «tassyklandy» — hemmesi hasaba alyndy.
- Dollar bilen limiti CEO belleýär: razylyksyz özüňizde näçe saklap bilýärsiňiz (şahsy bergi we hasabat puly). Limitden ýokary bolsa maliýe menejeriniň razylygy gerek.
- Siziň üçin pul alnan bolsa, baş sahypada kart peýda bolar: «Tassyklaýaryn: aldym» basyň.
## Ýalňyşdyňyz
- Tassyklanmadyk haýyşda — ony açyň → «Haýyşymy ýatyr».
- Tassyklananda — ony açyň → «Düzediş sora» we näme nädogrudygyny ýazyň.''',
    'treasurer': r'''## Maliýe menejeri
Siz seýfiň hasabyny alyp barýarsyňyz: haýyşlary tassyklaýarsyňyz, hereketleri ýazýarsyňyz we CEO-a hasabat berýärsiňiz. Siziň ýazgylaryňyz şol bada tassyklanýar. Öz şahsy pullaryňyzy «Işgär» giňişliginde ýazyň (ýokardaky geçiriji).
## Başlangyç (bir gezek)
- Baş sahypa → «Seýfdäki galyndyny girizmek»: her walýuta boýunça nagt puly sanaň. Eýýäm ýazylan amallar özi hasaba alnar.
- Ýene → Walýuta kurslary: manadyň we beýleki walýutalaryň dollara kursy. Iň soňkusy hereket edýär: günüň kursy ýa-da çalyşmanyň kursy.
- Ýene → Başlangyç bergiler: köne hasap boýunça kimiň näçe bergisi bar. Seýfiň galyndysy üýtgemeýär.
## Her gün
- Baş sahypa: dollar (ýaşyl) we manat (gök) — seýfde ýatan hakyky pul. Mämişi «≈ jem $» — hasaplanan, CEO-nyň hasap kursy boýunça. Günüň kursuny («1 $ = …») islän wagtyňyz ýazyň — ol çalyşmak we maslahat üçin; sary gyra — kursa 4 sagatdan köp, 5 %-den uly bökük bolsa programma gaýtadan sorar.
- Baş sahypa: seýfdäki jem $ bilen, sagda kurs «1 $ = …». Irden kursa basyň we günüň kursuny ýazyň — umumy jem täzeden hasaplanar. Sary gyra — şu gün kurs entek ýazylmadyk.
- «Kassa»: «Kassa» (girdeji, çalyşmakdan, galyndy, bergini gaýtarmak, CEO-dan, başga kassadan, karz, başga), «Kassadan» (kompaniýanyň çykdajylary, çalyşmaga, kompaniýanyň bergisini gaýtar, başga biri üçin, aýlyk, özüme karz), «Çalyşmak», «Aýlyk» we aşakda «Kassa karz». Görnüşlerde «Kimiň adyndan ýazýaryn»: özüm ýa-da başga adam — adyny ýazyp başlaň we saýlaň.
- Haýyşlar: ýokarda «Jemleme» — tassyklanmagyna garaşýanlar, möhleti geçenler, hasabatsyz hasabat puly, çykdajynyň galyndysy, aýlyk mukdary bellenmedik aýlyk, gaýtadan sanamak, kompaniýanyň CEO-a bergisi. Aşakda haýyşlar: «Tassykla» ýa-da sorag bilen «Düşündirmäge». «Doly resmileşdirilmedi» → «Resmileşdirmegi ýatlat».
- Ýene → Seýfi gaýtadan sanamak: hakykaty girizip, hasap bilen deňeşdiriň.
- Žurnal (aşakdaky bölüm): ýokarda «Adamlar | Žurnal» geçirijisi. Žurnal — gözleg we süzgüçler, günler boýunça ýazgylar, gysga setir «at · wagt · mukdar»; basyň — maksat, teswir, ýagdaý, ýene basyň — doly kartoçka. «Adamlar» — kim näçe bergili; basyň — şahsy bergi, hasabat puly, çäk we onuň ýazgylary.
## Adamlar
Ýene → Ulanyjylar: adamy goşuň (ady, wezipesi) we «Salgy arkaly çagyr» basyň — ol salgy we kod alar. Täze adam hemişe «Işgär», hukuklary administrator saýlaýar. Ady we wezipäni üýtgedip, öçürip we açyp bolýar.
## Aýlyk
Aýlyk CEO-nyň belleýän aýlyk mukdaryna goşulýar. Aýlyk mukdaryndan köp berseňiz, tapawut awtomatik usulda adamyň şahsy bergisi hökmünde ýazylýar we onuň limitine girýär.
## Ýalňyşlyklary düzetmek
Tassyklanan ýazgy üýtgedilmeýär. Ony açyň → «Ýalňyşlygy düzet»:
- «Maglumatlary düzet» — ýazgynyň maglumatlary bilen forma, sebäbini görkeziň;
- «Amal bolmandy» — diňe storno.
Žurnalda «düzedildi» asyl ýazgy, storno we täze ýazgy galar. Ýazgy eýýäm CEO-nyň hasabatynda ýa-da tassyklanan Excel-de bolsa, düzediş CEO «hawa» diýenden soň güýje girer, döwrüň Excel-i «wersiýa 2» bolup ýygnalar. Işgärleriň haýyşlary — Haýyşlar → «Düzedişler».
## Hasabatlar
- Ýene → CEO hasabaty: döwür, teswir → «CEO-ya iber».
- Ýene → Excel hasabatlary: döwrüň ahyrynda serwer hasabaty özi ýygnaýar — barlaň we tassyklaň, şondan soň ony CEO görýär. Islendik seneler üçin göçürip alyp bolýar. «Paýlaş» — islendik messenjere.
- «Vault-dan öňki arhiw» — köne hasap faýllary, galyndya girmeýär.
## Kassa karz
- Baş sahypa → «Kassa karz» → «Täze karz»: kimden karz alyndy we kim ylalaşdy (özüňiz ýazýarsyňyz), manat ýa-da $ mukdar, möhlet («Möhletsiz» ýa-da «Senä çenli»), nähili gaýtarmaly (şol walýutada ýa-da günüň hümmeti boýunça başgasynda), kontekst, dilhatyň suraty. Pul seýfe gelýär.
- Karza basyň: «Bölegini gaýtar» (näçe gezek bolsa-da) ýa-da «Hemmesini gaýtar». Mukdar seýfden çykýar, galyndy täzeden hasaplanýar, nola ýetende karz özi ýapylýar. Möhlet geçen bolsa — sary.
- Kompaniýanyň karzlar boýunça näçe bergidigi — «Arzalar» → «Jemleme» we «Kassa karz» penjiresinde. Excel-de karzlar we gaýtarmalar aýratyn setirler we «Karzlar» sahypasy bilen.''',
    'ceo': r'''## CEO
Seýfiň doly şekili «Syn» bellikde. Haýyşlary tassyklamak gerek däl: muny maliýe menejeri edýär. Öz şahsy pullaryňyz — «Işgär» giňişliginde.
## Syn
- Tegelek: seýfde walýutalar boýunça näme bar, hemmesi $ bilen. Bölüme basyň — jemi we paýy. Kursy bolmadyk walýuta aýratyn görkezilýär.
- Üç san: «Seýfe bergili», «Kompaniýa size bergili», «Tassyklanmagyna garaşýar». Basyň — takyk kim.
- «Kompaniýanyň bergileri» → «Karzlar: kompaniýa bergili»: kassa karzlary we gaýtarylmaly galyndy. Möhlet geçen bolsa — «Üns bermeli» bölüminde.
- «Üns beriň»: täze hasabat, möhleti geçenler, tapawutlar, täze adamlar, hasabatdan soňky düzedişler.
- Grafikler: 30 günüň galyndysy we hepdäniň günleri boýunça hereket.
## Siz näme edýärsiňiz
- Maliýe menejeriniň hasabatlary: «Üns beriň» → «Täze hasabat» ýa-da «Hasabatlar» bellik. Excel we arhiw — «Excel arhiwi» → «Ýükle» ýa-da «Paýlaş».
- Ýene → Limitler → adama basyň: $ bilen limit we aýlyk mukdary. Aýlyk mukdaryndan artyk alnan aýlyk adamyň bergisi bolýar we limite girýär.
- «Işgär» giňişligi → «Ýaz»: «Kassa» — goşant (yzyna gaýtarylmaýar), maýa goýum, kompaniýa karz, girdeji, başga; «Kassadan» — kompaniýanyň çykdajylary, çalyşmaga, kompaniýanyň bergisini gaýtar, başga biri üçin, aýlyk, özüme (yzyna gaýtarylmaýar).
- Hasabatdan soňky düzediş: kartda «öň / indi / sebäbi» görünýär → «Tassykla» ýa-da «Ret et». «Tassykla» basylandan soň döwrüň Excel-i «wersiýa 2» bolup täzeden ýygnalýar, köne wersiýa arhiwde galýar.
- Täze adamlar: «Üns beriň» → «Täze adamlar», eger administrator CEO tassyklamagyny açan bolsa.
- Ýene → Hasap kursy: mämişi «≈ jem $» şol kurs boýunça hasaplanýar. Menejeriň günüň kursy oňa täsir etmeýär — jem diňe pul hereketinden ýa-da siz hasap kursuny üýtgedeniňizde üýtgeýär. Synda günüň kursunyň nähili üýtgändigi görünýär.''',
    'admin': r'''## Administrator
- «Adamlar» bölümi: ýagdaýy bilen sanaw — onlaýn ýa-da haçan aragatnaşykda bolandygy.
- Ýene → Elýeterlilik hukuklary: hukuklary (Işgär, Maliýe menejeri, CEO, Administrator) diňe siz saýlaýarsyňyz. Adamyň kartasynda: ady, wezipesi, hukuklary, ýagdaýy, «Salgy arkaly çagyr», «Giriş ber». Täze işgärleri maliýe menejeri goşýar.
- Habarlaşmak: siziň girizýän belgileriňiz hemmeler üçin başlangyç belgiler. Her kim olary öz belgiler kitabynda üýtgedip biler, şondan soň siziň üýtgetmeleriňiz onda üýtgemeýär.
- Ýüzlenmeler: hemmeleriň soraglary we ýalňyşlyklary. Jogaby awtor görer.
- Serwer: aragatnaşyk, sinhronlamak, «Täze adamlary CEO tassyklaýar» sazlamasy, synag maglumatlaryny arassalamak (diňe synag döwründe).
- Ýene → Barlag tertibi: programma başga adamyň gözi bilen; her hereket siziňki hökmünde ýazylýar. Girmek — adama iki gezek basyň (setir yşyklanar, aşakda «… hökmünde girdiňiz»). Barlag tertibinde adyň aşagynda çal reňkde «barlag tertibi», çykmak — ýokardaky «↩ siziň adyňyz» düwmesine iki gezek basyň.''',
  },
  'en': {
    'invite': r'''## How to connect a new person
- More → Access rights → tap the person → «Invite by link» → «Share». They get a link to the app and an invitation code.
- The person opens the link, downloads Vault, opens it and taps «I have an invitation».
- In the «Invitation code» field they type the code from the message: 8 characters with letters. Not in the 6-digit field!
- In «Create a sign-in code» and «Repeat the code» they type THEIR OWN 6-digit code twice. It is not the phone's code, and nobody else is told it.
- They tap «Sign in by invitation». After that they sign in with their login and this code.
## Common mistakes
- The invitation code was typed into the normal sign-in («Login» / «Code»): tap «I have an invitation».
- Only 4 characters got pasted: the code went into the 6-digit field. Move to the «Invitation code» field.
- Letters do not appear: tap «Back» to close the keyboard, tap the field again or switch the keyboard language.
- The code expired (48 hours) or was already used: «Revoke» and issue a new invitation.
- The sign-in screen language is changed with the buttons at the top.''',
    'all': r'''## For everyone
Vault is the cash ledger of the main safe. Every money movement is recorded right away, from the phone.
- Sign in with fingerprint or face. It is asked only after the app is fully closed. Backup PIN: More → App sign-in.
- Language: More → Language. Theme: More → Theme (dark or light).
- Updates: when a new version is out, Vault shows «Version is available» → «Update». Your data stays.
- Without internet, operations and receipt photos are kept on the phone and sent automatically when there is a connection.
- Records are never deleted. Mistakes are fixed with «Fix a mistake» or «Request a correction».
- Never share your sign-in code or write it in a chat.
- A question or an app error: More → Request to administrator.
- Contacts (tab at the bottom): CEO, Cash Manager and administrator — who is online (● online — green), a call with the «1» or «2» button, a chat in WhatsApp or Telegram, imo. This is your own address book: «+» and edit next to every person, only you see these numbers, they are kept in your account and are not lost when you change phones. At first it holds the numbers the administrator entered.''',
    'employee': r'''## Employee
Home shows «My debt», «Advance» and two buttons: «Voice recorder» and «Record». Until a request is confirmed, it is «awaiting confirmation».
- «Record» → «From the cash desk» (what for): «Company expenses» — «Receipt now» is a company expense right away, «Receipt later» is an advance that stays on you until you report; «For exchange»; «For someone else»; «Salary»; «Loan to myself» (amount and repayment date).
- «Record» → «To the cash desk» (where the money comes from): «Revenue», «From exchange», «Remainder from work» (pick the expense — the amount fills in), «Repaying my debt», «Other».
- «From the cash desk» → «For someone else»: «CEO and family» — no debt. For anyone else type the name and tap the tick: the money stays on you until you report.
- Amount: the currency is on the right of the same field; swiping it up or down changes it by exactly one: TMT → $ → ₽ → €.
- Every form has «Context» and «+ item»: what was bought and for how much. If the change came back together with the list — tap «Returned right away» under the purchases total, and the expense closes in one record. The grey arrow by a record opens the linked operation (expense ↔ return, correction, exchange).
- Advance report: tap the «Advance» tile → how much was spent by receipt and how much returned. Without a receipt photo the report won't save.
- «Salary»: salary from the safe counts toward the month's salary amount. Anything above it becomes a personal debt.
- Currency in forms — manat or dollar.
- «From the cash desk» → «For exchange»: the money stays on you until you return what you got: «To the cash desk» → «From exchange». The deal rate is calculated by itself; if it differs a lot from the terminal rate, the manager sees it when confirming.
- «My requests»: the same «To the cash desk» and «From the cash desk» buttons, below a list — date, time, amount. Tap a line for details.
## Voice recorder
No time for fields — «Voice recorder» → microphone, speak up to 15 seconds (up to 5 recordings), choose «From the cash desk» or «To the cash desk», enter the amount → «Send». The request goes as «not completed», the amount is counted right away. The recording stays only on your phone. Later tap «Complete».
## Statuses and limit
- «awaiting confirmation» — the Cash Manager has not checked it yet.
- «needs clarification» — there is a question: read it, tap «Fix» and send again.
- «confirmed» — all counted.
- The CEO sets a limit in dollars: how much you can hold without approval (personal debt and advance). Above it, Cash Manager approval is needed.
- If someone took money for you, a card appears on Home: tap «I confirm: received».
## Made a mistake
- In an unconfirmed request — open it → «Cancel my request».
- In a confirmed one — open it → «Request a correction» and write what is wrong.''',
    'treasurer': r'''## Cash Manager
You keep the safe's records: confirm requests, record movements and report to the CEO. Your records are confirmed at once. Record your own money in the «Employee» space (switch at the top).
## Start (once)
- Home → «Enter the safe balance»: count the cash in each currency. Operations already recorded are taken into account.
- More → Exchange rates: rates of the manat and other currencies to the dollar. The latest one applies: today's rate or the exchange rate.
- More → Opening debts: who owes what from the old records. The safe balance does not change.
## Every day
- Home: dollars (green) and manat (blue) are the facts — what is in the safe. The orange «≈ total in $» is an estimate at the CEO's accounting rate. Enter today's rate («1 $ = …») any time — it is for exchanges and hints; a yellow border means the rate is over 4 hours old, a jump over 5 % is double-checked.
- Home: the safe total in $, on the right the rate «1 $ = …». In the morning tap the rate and enter today's rate — the total is recalculated. A yellow border means today's rate isn't entered yet.
- «Cash desk»: «To the cash desk» (revenue, from exchange, remainder, debt repayment, from CEO, from another safe, loan, other), «From the cash desk» (company expenses, for exchange, repay company debt, for someone else, salary, loan to myself), «Exchange», «Salary» and below «Loan to the cash desk». In the forms «Recording for»: yourself or another person — start typing the name and pick.
- Requests: on top the «Summary» — awaiting confirmation, overdue, advances without a report, expense remainders, salary without a set amount, recount, company's debt to the CEO. Below, requests: «Confirm» or «Ask to clarify» with a question. «Not completed» → «Remind to complete».
- More → Safe recount: enter the actual amount and compare.
- Journal (tab at the bottom): a «People | Journal» switch at the top. Journal — search and filters, records by day, a short line «name · time · amount»; tap — purpose, comment, status, tap again — the full card. «People» — who owes how much; tap — personal debt, advance, limit and their records.
## People
More → Users: add a person (name, position) and tap «Invite by link» — they get a link and a code. A new person is always «Employee»; the administrator chooses rights. You can change name and position, disable and enable.
## Salary
Salary counts toward the monthly amount set by the CEO. If you pay out more, the difference is automatically recorded as the person's personal debt and counts toward their limit.
## Fixing mistakes
A confirmed record is never overwritten. Open it → «Fix a mistake»:
- «Correct the data» — the form opens with the record's data; give a reason;
- «The operation did not happen» — reversal only.
The journal keeps the original marked «corrected», the reversal and the new record. If the record is already in a CEO report or an approved Excel, the correction takes effect after the CEO's «yes», and the period's Excel is rebuilt as «version 2». Employee requests — Requests → «Corrections».
## Reports
- More → CEO report: period, comment → «Send to CEO».
- More → Excel reports: at the end of each period the server builds the report — check and approve it, then the CEO sees it. Export for any dates. «Share» — to any messenger.
- «Archive before Vault» — old accounting files, not in the balance.
## Loan to the cash desk
- Home → «Loan to the cash desk» → «New loan»: who lent the money and who arranged it (you type them in), amount in TMT or $, term («No term» or «Until a date»), how to repay (in the same currency or in another one at the day rate), context, a photo of the receipt. The money comes into the safe.
- Tap a loan: «Repay part» (any number of times) or «Repay all». The amount leaves the safe, the balance is recalculated, at zero the loan closes by itself. Overdue — in yellow.
- How much the company owes on loans — in «Requests» → «Summary» and in the «Loan to the cash desk» window. In Excel loans and repayments are separate lines and a «Loans» sheet.''',
    'ceo': r'''## CEO
The whole picture is on the «Overview» tab. You do not confirm requests — the Cash Manager does. Your own money goes in the «Employee» space.
## Overview
- Circle: what is in the safe by currency, all in $. Tap a segment for the amount and share. A currency without a rate is shown separately.
- Three figures: «Owed to the safe», «Company owes you», «Awaiting confirmation». Tap to see who.
- «Company debts» → «Loans: the company owes»: loans to the cash desk and what is left to repay. Overdue — in «Needs attention».
- «Needs attention»: new report, overdue items, discrepancies, new people, corrections after a report.
- Charts: balance over 30 days and movement by weekday.
## What you do
- Cash Manager reports: «Needs attention» → «New report» or the «Reports» tab. Excel and archive — «Excel archive» → «Download» or «Share».
- More → Limits → tap a person: limit in $ and monthly salary. Salary above it becomes the person's debt and counts toward the limit.
- «Employee» space → «Record»: «To the cash desk» — contribution (non-refundable), investment, loan to the company, revenue, other; «From the cash desk» — company expenses, for exchange, repay company debt, for someone else, salary, for myself (non-refundable).
- Correction after a report: the card shows «was / now / reason» → «Approve» or «Reject». After «Approve» the period's Excel is rebuilt as «version 2»; the old one stays in the archive.
- New people: «Needs attention» → «New people», if the administrator turned on CEO approval.
- More → Accounting rate: the orange estimated total in $ uses it. The manager's daily rate does not affect it — the total changes only with money movement or when you change the accounting rate. The overview shows how the daily rate changed.''',
    'admin': r'''## Administrator
- «People» tab: a list with status — online or when last connected.
- More → Access rights: only you choose rights (Employee, Cash Manager, CEO, Administrator). In a person's card: name, position, rights, status, «Invite by link», «Issue sign-in». New employees are added by the Cash Manager.
- Contacts: the numbers you enter are the starting set for everyone. Each person can change them in their own address book, and after that your edits no longer change theirs.
- Requests to admin: questions and errors from everyone. The author sees the reply.
- Server: connection, sync, the «New people are approved by the CEO» setting, test data reset (test period only).
- More → Test mode: the app through someone else's eyes; every action is recorded as yours. To enter — double-tap the person (the line lights up, «You are signed in as …» appears below). In test mode «test mode» is shown in grey under the name; to leave — double-tap the «↩ your name» button at the top.''',
  },
  'uz': {
    'invite': r'''## Yangi odamni qanday ulash kerak
- Yana → Kirish huquqlari → odamni bosing → «Havola orqali taklif qilish» → «Ulashish». U ilova havolasi va taklif kodini oladi.
- Odam havolani ochadi, Vault ni yuklab oladi, ochadi va «Menda taklif bor» ni bosadi.
- «Taklif kodi» maydoniga xabardagi kodni yozadi: harfli 8 belgi. 6 raqamli maydonga emas!
- «Kirish kodini oʻylab toping» va «Kodni takrorlang» ga OʻZ 6 raqamli kodini ikki marta yozadi. Bu telefon kodi emas, uni hech kimga aytmaydi.
- «Taklif orqali kirish» ni bosadi. Keyin oʻz logini va shu kod bilan kiradi.
## Koʻp uchraydigan xatolar
- Taklif kodi oddiy kirishga («Login» / «Kod») yozildi: «Menda taklif bor» ni bosing.
- Faqat 4 belgi qoʻyildi: kod 6 raqamli maydonga qoʻyilgan. «Taklif kodi» maydoniga oʻting.
- Harflar chiqmayapti: klaviaturani yopish uchun «Orqaga» ni bosing, maydonni qayta bosing yoki tilni almashtiring.
- Kod muddati oʻtgan (48 soat) yoki ishlatilgan: «Bekor qilish» va yangi taklif bering.
- Kirish ekrani tili tepadagi tugmalar bilan oʻzgaradi.''',
    'all': r'''## Hamma uchun
Vault — bosh seyfdagi naqd pul hisobi. Pulning har bir harakati darhol telefondan yoziladi.
- Kirish barmoq izi yoki yuz bilan. Faqat ilova toʻliq yopilgandan keyin soʻraladi. Zaxira PIN: Yana → Ilovaga kirish.
- Til: Yana → Til. Mavzu: Yana → Mavzu (qorongʻi yoki yorugʻ).
- Yangilanishlar: yangi versiya chiqqanda Vault oʻzi «Versiya mavjud» oynasini koʻrsatadi → «Yangilash». Maʼlumotlar saqlanadi.
- Internet boʻlmasa, amallar va chek rasmlari telefonda yigʻiladi va aloqa paydo boʻlganda oʻzi ketadi.
- Yozuvlar oʻchirilmaydi. Xato «Xatoni tuzatish» yoki «Tuzatishni soʻrash» orqali tuzatiladi.
- Kirish kodingizni hech kimga bermang va chatga yozmang.
- Savol yoki ilovadagi xato: Yana → Administratorga murojaat.
- Aloqa (pastdagi boʻlim): CEO, moliya menejeri va administrator — kim onlayn (● onlayn — yashil), «1» yoki «2» tugmasi bilan qoʻngʻiroq, WhatsApp yoki Telegram da chat, imo. Bu sizning daftaringiz: har bir odam yonida «+» va tahrir bor, raqamlarni faqat siz koʻrasiz, ular hisobingizda saqlanadi va telefon almashtirsangiz yoʻqolmaydi. Boshida administrator kiritgan raqamlar turadi.''',
    'employee': r'''## Xodim
Bosh sahifada — «Mening qarzim», «Hisobdor» va ikki tugma: «Diktofon» va «Yozish». Soʻrov tasdiqlanmaguncha u «tasdiqlashni kutmoqda».
- «Yozish» → «Kassadan» (nima uchun olasiz): «Kompaniya xarajatlari» — «Chek hozir» darhol kompaniya xarajati, «Chek keyin» — hisobotgacha sizda turadi; «Almashtirishga»; «Boshqa odam uchun»; «Maosh»; «Oʻzimga qarz» (summa va qaytarish muddati).
- «Yozish» → «Kassaga» (pul qayerdan): «Tushum», «Almashtirishdan», «Ishdan qoldiq» (xarajatni tanlang — summa oʻzi qoʻyiladi), «Oʻz qarzimni qaytaraman», «Boshqa».
- «Kassadan» → «Boshqa odam uchun»: «CEO va oilasi» — qarzsiz. Boshqa har qanday odam uchun ismini yozing va belgini bosing: hisobot berguningizcha pul sizda turadi.
- Summa: valyuta oʻsha maydonning oʻng tomonida, uni yuqoriga yoki pastga sursangiz roppa-rosa bittaga oʻzgaradi: manat → $ → ₽ → €.
- Hamma joyda «Kontekst» va «+ band» bor: nima va qanchaga sotib olindi. Qaytimni roʻyxat bilan birga olib kelishsa — xaridlar summasi ostida «Darhol qaytarildi» ni bosing, xarajat bitta yozuv bilan yopiladi. Yozuv yonidagi kulrang strelka bogʻliq amalni ochadi (xarajat ↔ qaytarish, tuzatish, almashtirish).
- Hisobdor pul boʻyicha hisobot: «Hisobdor» plitkasini bosing → chek boʻyicha qancha sarflandi va qancha qaytarildi. Chek suratisiz hisobot saqlanmaydi.
- «Maosh»: seyfdan olingan maosh oyning maosh miqdoriga hisoblanadi. Undan ortigʻi shaxsiy qarz boʻladi.
- Formalarda valyuta — manat yoki dollar.
- «Kassadan» → «Almashtirishga»: almashtirilganini qaytarmaguningizcha pul sizda turadi: «Kassaga» → «Almashtirishdan». Bitim kursi oʻzi hisoblanadi; terminal kursidan ancha farq qilsa, menejer tasdiqlashda koʻradi.
- «Mening soʻrovlarim»: oʻsha «Kassaga» va «Kassadan» tugmalari, pastda roʻyxat — sana, vaqt, summa. Qatorni bosing — tafsilotlar.
## Diktofon
Maydonlarni toʻldirishga vaqt yoʻq boʻlsa — «Diktofon» → mikrofon, 15 soniyagacha gapiring (5 tagacha yozuv), «Kassadan» yoki «Kassaga» ni tanlang, summani kiriting → «Yuborish». Soʻrov «toʻliq rasmiylashtirilmagan» boʻlib ketadi, summa darhol hisobga olinadi. Yozuv faqat telefoningizda qoladi. Keyin «Toʻldirish» ni bosing.
## Holatlar va limit
- «tasdiqlashni kutmoqda» — moliya menejeri hali tekshirmagan.
- «aniqlashtirish kerak» — savol bor: oʻqing, «Tuzatish»ni bosing va qayta yuboring.
- «tasdiqlandi» — hammasi hisobga olindi.
- Dollardagi limitni CEO belgilaydi: roziliksiz oʻzingizda qancha ushlab tura olasiz (shaxsiy qarz va hisobdor pul). Limitdan ortiq boʻlsa moliya menejerining roziligi kerak.
- Siz uchun pul olingan boʻlsa, bosh sahifada karta chiqadi: «Tasdiqlayman: oldim»ni bosing.
## Adashdingiz
- Tasdiqlanmagan soʻrovda — uni oching → «Soʻrovimni bekor qilish».
- Tasdiqlanganda — uni oching → «Tuzatishni soʻrash» va nima notoʻgʻriligini yozing.''',
    'treasurer': r'''## Moliya menejeri
Siz seyf hisobini yuritasiz: soʻrovlarni tasdiqlaysiz, harakatlarni yozasiz va CEO ga hisobot berasiz. Sizning yozuvlaringiz darhol tasdiqlanadi. Oʻz shaxsiy pulingizni «Xodim» maydonida yozing (yuqoridagi almashtirgich).
## Boshlash (bir marta)
- Bosh sahifa → «Seyfdagi qoldiqni kiritish»: har bir valyuta boʻyicha naqd pulni sanang. Allaqachon yozilgan amallar oʻzi hisobga olinadi.
- Yana → Valyuta kurslari: manat va boshqa valyutalarning dollarga kursi. Oxirgisi amal qiladi: kunlik kurs yoki almashtirish kursi.
- Yana → Boshlangʻich qarzlar: eski hisob boʻyicha kim qancha qarzdor. Seyf qoldigʻi oʻzgarmaydi.
## Har kuni
- Bosh sahifa: dollar (yashil) va manat (koʻk) — seyfdagi haqiqiy pul. Toʻq sariq «≈ jami $» — hisoblangan, CEO ning hisob kursi boʻyicha. Kunlik kursni («1 $ = …») istalgan vaqtda yozing — u almashtirish va maslahat uchun; sariq hoshiya — kursga 4 soatdan koʻp boʻldi, 5 % dan katta sakrashni ilova qayta soʻraydi.
- Bosh sahifa: seyfdagi jami $ da, oʻngda kurs «1 $ = …». Ertalab kursni bosing va kunlik kursni yozing — umumiy summa qayta hisoblanadi. Sariq hoshiya — bugun kurs hali yozilmagan.
- «Kassa»: «Kassaga» (tushum, almashtirishdan, qoldiq, qarzni qaytarish, CEO dan, boshqa kassadan, qarz, boshqa), «Kassadan» (kompaniya xarajatlari, almashtirishga, kompaniya qarzini qaytarish, boshqa odam uchun, maosh, oʻzimga qarz), «Almashtirish», «Maosh» va pastda «Kassaga qarz». Shakllarda «Kimning nomidan yozaman»: oʻzim yoki boshqa odam — ismini yozishni boshlang va tanlang.
- Soʻrovlar: tepada «Xulosa» — tasdiqlashni kutayotganlar, muddati oʻtganlar, hisobotsiz hisobdor pul, xarajat qoldigʻi, oylik belgilanmagan maosh, qayta sanash, kompaniyaning CEO ga qarzi. Pastda soʻrovlar: «Tasdiqlash» yoki savol bilan «Aniqlashtirishga». «Toʻliq rasmiylashtirilmagan» → «Toʻldirishni eslatish».
- Yana → Seyfni qayta sanash: haqiqiy summani kiritib, hisob bilan solishtiring.
- Jurnal (pastdagi boʻlim): tepada «Odamlar | Jurnal» almashtirgichi. Jurnal — qidiruv va filtrlar, kunlar boʻyicha yozuvlar, qisqa qator «ism · vaqt · summa»; bosing — maqsad, izoh, holat, yana bosing — toʻliq karta. «Odamlar» — kim qancha qarzdor; bosing — shaxsiy qarz, hisobdor pul, limit va uning yozuvlari.
## Odamlar
Yana → Foydalanuvchilar: odamni qoʻshing (ism, lavozim) va «Havola orqali taklif qilish»ni bosing — u havola va kod oladi. Yangi odam doim «Xodim», huquqlarni administrator tanlaydi. Ism va lavozimni oʻzgartirish, oʻchirish va yoqish mumkin.
## Maosh
Maosh CEO belgilagan oylikka hisoblanadi. Oylikdan koʻp bersangiz, farq avtomatik ravishda odamning shaxsiy qarzi sifatida yoziladi va uning limitiga kiradi.
## Xatolarni tuzatish
Tasdiqlangan yozuv qayta yozilmaydi. Uni oching → «Xatoni tuzatish»:
- «Maʼlumotlarni tuzatish» — yozuv maʼlumotlari bilan shakl, sababini koʻrsating;
- «Amal boʻlmagan» — faqat storno.
Jurnalda «tuzatildi» asl yozuv, storno va yangi yozuv qoladi. Yozuv allaqachon CEO hisobotida yoki tasdiqlangan Excel da boʻlsa, tuzatish CEO «ha» deganidan keyin kuchga kiradi, davr Excel i «versiya 2» boʻlib yigʻiladi. Xodimlarning soʻrovlari — Soʻrovlar → «Tuzatishlar».
## Hisobotlar
- Yana → CEO hisoboti: davr, izoh → «CEO ga yuborish».
- Yana → Excel hisobotlari: davr oxirida server hisobotni oʻzi yigʻadi — tekshiring va tasdiqlang, shundan keyin uni CEO koʻradi. Istalgan sanalar uchun yuklab olish mumkin. «Ulashish» — istalgan messenjerga.
- «Vault dan oldingi arxiv» — eski hisob fayllari, qoldiqqa kirmaydi.
## Kassaga qarz
- Bosh sahifa → «Kassaga qarz» → «Yangi qarz»: kimdan qarz olindi va kim kelishdi (oʻzingiz yozasiz), manat yoki $ da summa, muddat («Muddatsiz» yoki «Sanagacha»), qanday qaytarish (oʻsha valyutada yoki kun kursi boʻyicha boshqasida), kontekst, tilxat surati. Pul seyfga keladi.
- Qarzni bosing: «Qismini qaytarish» (necha marta boʻlsa ham) yoki «Hammasini qaytarish». Summa seyfdan chiqadi, qoldiq qayta hisoblanadi, nolga yetganda qarz oʻzi yopiladi. Muddat oʻtgan boʻlsa — sariq.
- Kompaniya qarzlar boʻyicha qancha qarzdorligi — «Arizalar» → «Xulosa» va «Kassaga qarz» oynasida. Excel da qarzlar va qaytarishlar alohida qatorlar va «Qarzlar» varagʻi bilan.''',
    'ceo': r'''## CEO
Seyfning toʻliq manzarasi «Sharh» yorligʻida. Soʻrovlarni tasdiqlash shart emas: buni moliya menejeri qiladi. Oʻz shaxsiy pulingiz — «Xodim» maydonida.
## Sharh
- Doira: seyfda valyutalar boʻyicha nima bor, hammasi $ da. Boʻlakka bosing — summa va ulush. Kursi yoʻq valyuta alohida koʻrsatiladi.
- Uch raqam: «Seyfga qarzdor», «Kompaniya sizga qarzdor», «Tasdiqlashni kutmoqda». Bosing — aynan kim.
- «Kompaniya qarzlari» → «Qarzlar: kompaniya qarzdor»: kassaga qarzlar va qaytarilishi kerak qoldiq. Muddat oʻtgan boʻlsa — «Eʼtibor talab qiladi» da.
- «Eʼtibor talab qiladi»: yangi hisobot, muddati oʻtganlar, farqlar, yangi odamlar, hisobotdan keyingi tuzatishlar.
- Grafiklar: 30 kunlik qoldiq va hafta kunlari boʻyicha harakat.
## Siz nima qilasiz
- Moliya menejeri hisobotlari: «Eʼtibor talab qiladi» → «Yangi hisobot» yoki «Hisobotlar» yorligʻi. Excel va arxiv — «Excel arxivi» → «Yuklab olish» yoki «Ulashish».
- Yana → Limitlar → odamga bosing: $ dagi limit va oylik maosh. Oylikdan ortiq maosh odamning qarzi boʻladi va limitga kiradi.
- «Xodim» maydoni → «Yozish»: «Kassaga» — hissa (qaytarilmaydi), investitsiya, kompaniyaga qarz, tushum, boshqa; «Kassadan» — kompaniya xarajatlari, almashtirishga, kompaniya qarzini qaytarish, boshqa odam uchun, maosh, oʻzimga (qaytarilmaydi).
- Hisobotdan keyingi tuzatish: kartada «edi / boʻldi / sabab» koʻrinadi → «Tasdiqlash» yoki «Rad etish». «Tasdiqlash»dan keyin davr Excel i «versiya 2» boʻlib qayta yigʻiladi, eski versiya arxivda qoladi.
- Yangi odamlar: «Eʼtibor talab qiladi» → «Yangi odamlar», agar administrator CEO tasdiqlashini yoqqan boʻlsa.
- Yana → Hisob kursi: toʻq sariq «≈ jami $» shu kurs boʻyicha hisoblanadi. Menejerning kunlik kursi unga taʼsir qilmaydi — jami faqat pul harakatidan yoki siz hisob kursini oʻzgartirganingizda oʻzgaradi. Sharhda kunlik kurs qanday oʻzgargani koʻrinadi.''',
    'admin': r'''## Administrator
- «Odamlar» boʻlimi: holati bilan roʻyxat — onlayn yoki qachon aloqada boʻlgani.
- Yana → Kirish huquqlari: huquqlarni (Xodim, Moliya menejeri, CEO, Administrator) faqat siz tanlaysiz. Odam kartasida: ism, lavozim, huquqlar, holat, «Havola orqali taklif qilish», «Kirish berish». Yangi xodimlarni moliya menejeri qoʻshadi.
- Aloqa: siz kiritgan raqamlar hamma uchun boshlangʻich. Har kim ularni oʻz daftarida oʻzgartirishi mumkin, shundan keyin sizning tahrirlaringiz unda oʻzgarmaydi.
- Murojaatlar: hammaning savollari va xatolari. Javobni muallif koʻradi.
- Server: aloqa, sinxronlash, «Yangi odamlarni CEO tasdiqlaydi» sozlamasi, test maʼlumotlarini tozalash (faqat test davrida).
- Yana → Tekshiruv rejimi: ilova boshqa odam koʻzi bilan; har bir harakat sizniki sifatida yoziladi. Kirish — odamni ikki marta bosing (qator yonadi, pastda «… sifatida kirdingiz»). Tekshiruv rejimida ism ostida kulrang «tekshiruv rejimi», chiqish — tepadagi «↩ ismingiz» tugmasini ikki marta bosing.''',
  },
};
