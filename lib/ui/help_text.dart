// Инструкция внутри приложения: у каждой роли своя. Строки: «## » — заголовок, «- » — пункт, остальное — абзац.

const kHelp = <String, Map<String, String>>{
  'ru': {
    'all': r'''## Для всех
Vault — учёт наличных главного сейфа. Каждое движение денег записывается сразу, с телефона.
- Вход по отпечатку пальца или лицу. Спрашивается только после полного закрытия приложения. Запасной PIN: Ещё → Вход в приложение.
- Язык: Ещё → Язык. Тема: Ещё → Тема (тёмная или светлая).
- Обновления: когда выходит новая версия, Vault сам покажет окно «Доступна версия» → «Обновить». Данные сохраняются.
- Без интернета операции и фото чеков копятся в телефоне и уходят сами, когда появится связь.
- Записи не удаляются. Ошибку исправляют через «Исправить ошибку» или «Запросить исправление».
- Код входа никому не передавайте и не пишите в чат.
- Вопрос или ошибка в приложении: Ещё → Обращение к администратору.''',
    'employee': r'''## Сотрудник
Любое движение денег записывайте сразу, через «+» внизу. Пока заявку не подтвердили, она «ждёт подтверждения».
- «Взял» → сумма, валюта, цель. «Личное» — ваш долг, укажите срок возврата. «Подотчёт» — потом отчёт по чеку. «Расход компании» — сразу на компанию.
- «Взял» → «Для другого»: для коллеги долг ляжет на него, когда он нажмёт «Подтверждаю: получил». Для CEO или семьи долга на вас нет.
- «Положил» → сумма и источник: выручка, возврат, прочее.
- «Возврат долга» уменьшает ваш личный долг.
- «Отчёт по чеку» → сколько потратили и сколько вернули. Без фото чека отчёт не сохранится.
- В «Контексте» можно расписать покупки с ценами. Если потратили меньше взятого, в карточке появится «Остаток» и кнопка «Вернул остаток» — нажмите её, когда положите остаток в сейф.
- «Зарплата»: ЗП из сейфа засчитывается в ваш оклад за месяц. Всё, что сверх оклада, станет личным долгом.
## Диктофон
Нет времени заполнять поля — нажмите микрофон на главной, наговорите до 15 секунд (до 5 записей на событие) и введите сумму. Заявка уйдёт как «не оформлено», сумма сразу учтётся. Запись остаётся только в вашем телефоне. Позже нажмите «Дооформить» и добавьте цель, чек и пару слов.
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
- Ещё → Курсы валют: курс маната и других валют к доллару. Курс из обмена важнее ручного.
- Ещё → Начальные долги: кто сколько должен по старому учёту. Остаток сейфа не меняется.
## Каждый день
- Заявки: «Подтвердить» или «На уточнение» с вопросом. «Не оформлено» → «Напомнить оформить».
- «+» или «Быстро записать»: обмен, приём из другой кассы, движение CEO, зарплата.
- Ещё → Пересчёт сейфа: введите факт и сверьте с расчётом.
- Журнал: поиск и фильтры по всем записям.
- «Внимание» на главной: просрочки, подотчёт без отчёта, остаток расхода не вернули, ЗП без оклада.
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
- «Архив до Vault» — старые файлы учёта, в остаток не входят.''',
    'ceo': r'''## CEO
Вся картина сейфа — на вкладке «Обзор». Подтверждать заявки не нужно: это делает финансовый менеджер. Свои личные деньги — в пространстве «Сотрудник».
## Обзор
- Круг: что лежит в сейфе по валютам, всё в $. Нажмите на сектор — сумма и доля. Валюта без курса показана отдельно.
- Три цифры: «Должны сейфу», «Компания должна вам», «Ждут подтверждения». Нажмите — кто именно.
- «Требует внимания»: новый отчёт, просрочки, расхождения, новые люди, исправления после отчёта.
- Графики: остаток за 30 дней и движение по дням недели.
## Что делаете вы
- Отчёты финансового менеджера: «Требует внимания» → «Новый отчёт» или вкладка «Отчёты». Excel и архив — «Архив Excel» → «Скачать» или «Поделиться».
- Ещё → Лимиты → нажмите на человека: лимит в $ и оклад в месяц. ЗП сверх оклада становится долгом человека и входит в лимит.
- «+» → «CEO»: что вы дали в кассу или забрали — вклад, инвестиция, долг компании, без возврата, возврат долга.
- Исправление после отчёта: в карточке видно «было / стало / причина» → «Утвердить» или «Отклонить». После «Утвердить» Excel за период пересобирается как «версия 2», старая версия остаётся в архиве.
- Новые люди: «Требует внимания» → «Новые люди», если администратор включил утверждение CEO.''',
    'admin': r'''## Администратор
- Люди: права (Сотрудник, Финансовый менеджер, CEO, Администратор) выбираете только вы. Людей добавляет финансовый менеджер, вы тоже можете.
- В карточке человека: имя, должность, права, статус, «Пригласить по ссылке», «Выдать вход».
- Видно, кто онлайн и когда был на связи.
- Обращения: вопросы и ошибки от всех. Ответ увидит автор.
- Сервер: связь, синхронизация, настройка «Новых людей утверждает CEO», сброс тестовых данных (только в тестовый период).
- Режим проверки: приложение глазами другого человека; каждое действие записывается как ваше.''',
  },
  'tk': {
    'all': r'''## Hemmeler üçin
Vault — baş seýfdäki nagt pulyň hasaby. Pulyň her hereketi şol bada telefondan ýazylýar.
- Giriş barmak yzy ýa-da ýüz bilen. Diňe programma doly ýapylandan soň soralýar. Ätiýaçlyk PIN: Ýene → Programma giriş.
- Dil: Ýene → Dil. Tema: Ýene → Tema (garaňky ýa-da ýagty).
- Täzelenmeler: täze wersiýa çykanda Vault özi «Wersiýa elýeterli» penjiresini görkezer → «Täzele». Maglumatlar saklanýar.
- Internet bolmasa, amallar we çek suratlary telefonda toplanýar we aragatnaşyk bolanda özi gidýär.
- Ýazgylar pozulmaýar. Ýalňyşlyk «Ýalňyşlygy düzet» ýa-da «Düzediş sora» arkaly düzedilýär.
- Giriş koduňyzy hiç kime bermäň we çata ýazmaň.
- Sorag ýa-da programmadaky ýalňyşlyk: Ýene → Administratora ýüzlenme.''',
    'employee': r'''## Işgär
Pulyň islendik hereketini şol bada, aşakdaky «+» arkaly ýazyň. Haýyş tassyklanýança «tassyklanmagyna garaşýar».
- «Aldy» → jemi, walýuta, maksat. «Şahsy» — siziň bergiňiz, gaýtarmaly wagty görkeziň. «Hasabat puly» — soň çek boýunça hasabat. «Kompaniýanyň çykdajysy» — göni kompaniýa.
- «Aldy» → «Başga biri üçin»: kärdeş üçin bergi ol «Tassyklaýaryn: aldym» diýende onuň üstüne düşýär. CEO ýa-da maşgala üçin sizde bergi ýok.
- «Goýdy» → jemi we çeşme: girdeji, gaýtarym, beýlekiler.
- «Bergini gaýtarmak» şahsy bergiňizi azaldýar.
- «Çek boýunça hasabat» → näçe harçlandy we näçe gaýtaryldy. Çekiň suraty bolmasa hasabat ýatda saklanmaýar.
- «Kontekstde» satyn alnanlary bahasy bilen ýazyp bolýar. Alnandan az harçlanan bolsa, kartda «Galyndy» we «Galyndyny gaýtardym» düwmesi peýda bolar — galyndyny seýfe goýanyňyzda basyň.
- «Aýlyk»: seýfden alnan aýlyk aýlyk mukdaryňyza goşulýar. Aýlykdan artygy şahsy bergi bolar.
## Diktofon
Meýdanlara wagt ýok bolsa — baş sahypada mikrofona basyň, 15 sekunda çenli gürläň (bir waka 5 ýazga çenli) we jemi giriziň. Haýyş «doly resmileşdirilmedi» bolup gider, jemi şol bada hasaba alnar. Ýazgy diňe siziň telefonyňyzda galýar. Soň «Doly resmileşdir» basyp, maksady, çeki we birnäçe söz goşuň.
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
- Ýene → Walýuta kurslary: manadyň we beýleki walýutalaryň dollara kursy. Çalyşmanyň kursy el bilen girizilenden möhüm.
- Ýene → Başlangyç bergiler: köne hasap boýunça kimiň näçe bergisi bar. Seýfiň galyndysy üýtgemeýär.
## Her gün
- Haýyşlar: «Tassykla» ýa-da sorag bilen «Düşündirmäge». «Doly resmileşdirilmedi» → «Resmileşdirmegi ýatlat».
- «+» ýa-da «Çalt ýazmak»: çalyşmak, başga kassadan kabul etmek, CEO hereketi, aýlyk.
- Ýene → Seýfi gaýtadan sanamak: hakykaty girizip, hasap bilen deňeşdiriň.
- Žurnal: ähli ýazgylar boýunça gözleg we süzgüçler.
- Baş sahypadaky «Üns beriň»: möhleti geçenler, hasabatsyz hasabat puly, gaýtarylmadyk galyndy, aýlyk mukdary bellenmedik aýlyk.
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
- «Vault-dan öňki arhiw» — köne hasap faýllary, galyndya girmeýär.''',
    'ceo': r'''## CEO
Seýfiň doly şekili «Syn» bellikde. Haýyşlary tassyklamak gerek däl: muny maliýe menejeri edýär. Öz şahsy pullaryňyz — «Işgär» giňişliginde.
## Syn
- Tegelek: seýfde walýutalar boýunça näme bar, hemmesi $ bilen. Bölüme basyň — jemi we paýy. Kursy bolmadyk walýuta aýratyn görkezilýär.
- Üç san: «Seýfe bergili», «Kompaniýa size bergili», «Tassyklanmagyna garaşýar». Basyň — takyk kim.
- «Üns beriň»: täze hasabat, möhleti geçenler, tapawutlar, täze adamlar, hasabatdan soňky düzedişler.
- Grafikler: 30 günüň galyndysy we hepdäniň günleri boýunça hereket.
## Siz näme edýärsiňiz
- Maliýe menejeriniň hasabatlary: «Üns beriň» → «Täze hasabat» ýa-da «Hasabatlar» bellik. Excel we arhiw — «Excel arhiwi» → «Ýükle» ýa-da «Paýlaş».
- Ýene → Limitler → adama basyň: $ bilen limit we aýlyk mukdary. Aýlyk mukdaryndan artyk alnan aýlyk adamyň bergisi bolýar we limite girýär.
- «+» → «CEO»: kassa näme berendigiňiz ýa-da aldygyňyz — goşant, maýa goýum, kompaniýanyň bergisi, gaýtarylmaýan, bergini gaýtarmak.
- Hasabatdan soňky düzediş: kartda «öň / indi / sebäbi» görünýär → «Tassykla» ýa-da «Ret et». «Tassykla» basylandan soň döwrüň Excel-i «wersiýa 2» bolup täzeden ýygnalýar, köne wersiýa arhiwde galýar.
- Täze adamlar: «Üns beriň» → «Täze adamlar», eger administrator CEO tassyklamagyny açan bolsa.''',
    'admin': r'''## Administrator
- Adamlar: hukuklary (Işgär, Maliýe menejeri, CEO, Administrator) diňe siz saýlaýarsyňyz. Adamlary maliýe menejeri goşýar, siz hem goşup bilersiňiz.
- Adamyň kartynda: ady, wezipesi, hukuklary, ýagdaýy, «Salgy arkaly çagyr», «Giriş ber».
- Kimiň onlaýndygy we haçan aragatnaşykda bolandygy görünýär.
- Ýüzlenmeler: hemmelerden soraglar we ýalňyşlyklar. Jogaby awtor görer.
- Serwer: aragatnaşyk, sinhronlamak, «Täze adamlary CEO tassyklaýar» sazlamasy, synag maglumatlaryny arassalamak (diňe synag döwründe).
- Barlag tertibi: programma başga adamyň gözi bilen; her hereket siziňki hökmünde ýazylýar.''',
  },
  'en': {
    'all': r'''## For everyone
Vault is the cash ledger of the main safe. Every money movement is recorded right away, from the phone.
- Sign in with fingerprint or face. It is asked only after the app is fully closed. Backup PIN: More → App sign-in.
- Language: More → Language. Theme: More → Theme (dark or light).
- Updates: when a new version is out, Vault shows «Version is available» → «Update». Your data stays.
- Without internet, operations and receipt photos are kept on the phone and sent automatically when there is a connection.
- Records are never deleted. Mistakes are fixed with «Fix a mistake» or «Request a correction».
- Never share your sign-in code or write it in a chat.
- A question or an app error: More → Request to administrator.''',
    'employee': r'''## Employee
Record every money movement right away with «+» at the bottom. Until confirmed, a request is «awaiting confirmation».
- «Took» → amount, currency, purpose. «Personal» is your debt — set a return date. «Advance» — a receipt report later. «Company expense» — goes straight to the company.
- «Took» → «For someone else»: for a colleague, the debt moves to them when they tap «I confirm: received». For the CEO or family there is no debt on you.
- «Put in» → amount and source: revenue, refund, other.
- «Debt repayment» reduces your personal debt.
- «Receipt report» → how much was spent and returned. It is not saved without a receipt photo.
- In «Context» you can list purchases with prices. If you spent less than you took, the card shows «Remainder» and a «Returned the remainder» button — tap it when you put the rest back.
- «Salary»: salary taken from the safe counts toward your monthly salary. Anything above it becomes a personal debt.
## Voice recorder
No time for fields — tap the microphone on Home, speak up to 15 seconds (up to 5 recordings per event) and enter the amount. The request goes as «not completed», the amount counts right away. The recording stays only on your phone. Later tap «Complete» and add the purpose, receipt and a few words.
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
- More → Exchange rates: rates of the manat and other currencies to the dollar. A rate from an exchange beats a manual one.
- More → Opening debts: who owes what from the old records. The safe balance does not change.
## Every day
- Requests: «Confirm» or «Ask to clarify» with a question. «Not completed» → «Remind to complete».
- «+» or «Quick entry»: exchange, receipt from another safe, CEO movement, salary.
- More → Safe recount: enter the actual amount and compare.
- Journal: search and filters across all records.
- «Attention» on Home: overdue items, advances without a report, unreturned expense remainders, salary without a set amount.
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
- «Archive before Vault» — old accounting files, not in the balance.''',
    'ceo': r'''## CEO
The whole picture is on the «Overview» tab. You do not confirm requests — the Cash Manager does. Your own money goes in the «Employee» space.
## Overview
- Circle: what is in the safe by currency, all in $. Tap a segment for the amount and share. A currency without a rate is shown separately.
- Three figures: «Owed to the safe», «Company owes you», «Awaiting confirmation». Tap to see who.
- «Needs attention»: new report, overdue items, discrepancies, new people, corrections after a report.
- Charts: balance over 30 days and movement by weekday.
## What you do
- Cash Manager reports: «Needs attention» → «New report» or the «Reports» tab. Excel and archive — «Excel archive» → «Download» or «Share».
- More → Limits → tap a person: limit in $ and monthly salary. Salary above it becomes the person's debt and counts toward the limit.
- «+» → «CEO»: what you gave to the safe or took — contribution, investment, company debt, non-refundable, debt repayment.
- Correction after a report: the card shows «was / now / reason» → «Approve» or «Reject». After «Approve» the period's Excel is rebuilt as «version 2»; the old one stays in the archive.
- New people: «Needs attention» → «New people», if the administrator turned on CEO approval.''',
    'admin': r'''## Administrator
- People: only you choose rights (Employee, Cash Manager, CEO, Administrator). The Cash Manager adds people; you can too.
- In a person's card: name, position, rights, status, «Invite by link», «Issue sign-in».
- You see who is online and when they were last connected.
- Requests: questions and errors from everyone. The author sees the reply.
- Server: connection, sync, the «New people are approved by the CEO» setting, test data reset (test period only).
- Test mode: the app through another person's eyes; every action is recorded as yours.''',
  },
  'uz': {
    'all': r'''## Hamma uchun
Vault — bosh seyfdagi naqd pul hisobi. Pulning har bir harakati darhol telefondan yoziladi.
- Kirish barmoq izi yoki yuz bilan. Faqat ilova toʻliq yopilgandan keyin soʻraladi. Zaxira PIN: Yana → Ilovaga kirish.
- Til: Yana → Til. Mavzu: Yana → Mavzu (qorongʻi yoki yorugʻ).
- Yangilanishlar: yangi versiya chiqqanda Vault oʻzi «Versiya mavjud» oynasini koʻrsatadi → «Yangilash». Maʼlumotlar saqlanadi.
- Internet boʻlmasa, amallar va chek rasmlari telefonda yigʻiladi va aloqa paydo boʻlganda oʻzi ketadi.
- Yozuvlar oʻchirilmaydi. Xato «Xatoni tuzatish» yoki «Tuzatishni soʻrash» orqali tuzatiladi.
- Kirish kodingizni hech kimga bermang va chatga yozmang.
- Savol yoki ilovadagi xato: Yana → Administratorga murojaat.''',
    'employee': r'''## Xodim
Pulning har qanday harakatini darhol pastdagi «+» orqali yozing. Soʻrov tasdiqlanmaguncha «tasdiqlashni kutmoqda».
- «Oldi» → summa, valyuta, maqsad. «Shaxsiy» — sizning qarzingiz, qaytarish muddatini koʻrsating. «Hisobdor» — keyin chek boʻyicha hisobot. «Kompaniya xarajati» — toʻgʻridan-toʻgʻri kompaniyaga.
- «Oldi» → «Boshqa odam uchun»: hamkasb uchun qarz u «Tasdiqlayman: oldim» deganda unga oʻtadi. CEO yoki oila uchun sizda qarz yoʻq.
- «Qoʻydi» → summa va manba: tushum, qaytarish, boshqa.
- «Qarzni qaytarish» shaxsiy qarzingizni kamaytiradi.
- «Chek boʻyicha hisobot» → qancha sarflandi va qancha qaytarildi. Chek rasmisiz hisobot saqlanmaydi.
- «Kontekst»da xaridlarni narxi bilan yozish mumkin. Olgandan kam sarflagan boʻlsangiz, kartada «Qoldiq» va «Qoldiqni qaytardim» tugmasi chiqadi — qoldiqni seyfga qoʻyganingizda bosing.
- «Maosh»: seyfdan olingan maosh oylik maoshingizga hisoblanadi. Maoshdan ortigʻi shaxsiy qarz boʻladi.
## Diktofon
Maydonlarga vaqt yoʻq boʻlsa — bosh sahifada mikrofonni bosing, 15 soniyagacha gapiring (bir voqeaga 5 tagacha yozuv) va summani kiriting. Soʻrov «toʻliq rasmiylashtirilmagan» boʻlib ketadi, summa darhol hisobga olinadi. Yozuv faqat telefoningizda qoladi. Keyin «Toʻldirish»ni bosib, maqsad, chek va bir necha soʻz qoʻshing.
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
- Yana → Valyuta kurslari: manat va boshqa valyutalarning dollarga kursi. Almashtirish kursi qoʻlda kiritilganidan muhimroq.
- Yana → Boshlangʻich qarzlar: eski hisob boʻyicha kim qancha qarzdor. Seyf qoldigʻi oʻzgarmaydi.
## Har kuni
- Soʻrovlar: «Tasdiqlash» yoki savol bilan «Aniqlashtirishga». «Toʻliq rasmiylashtirilmagan» → «Toʻldirishni eslatish».
- «+» yoki «Tez yozish»: almashtirish, boshqa kassadan qabul, CEO harakati, maosh.
- Yana → Seyfni qayta sanash: haqiqiy summani kiritib, hisob bilan solishtiring.
- Jurnal: barcha yozuvlar boʻyicha qidiruv va filtrlar.
- Bosh sahifadagi «Diqqat»: muddati oʻtganlar, hisobotsiz hisobdor pul, qaytarilmagan qoldiq, oylik belgilanmagan maosh.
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
- «Vault dan oldingi arxiv» — eski hisob fayllari, qoldiqqa kirmaydi.''',
    'ceo': r'''## CEO
Seyfning toʻliq manzarasi «Sharh» yorligʻida. Soʻrovlarni tasdiqlash shart emas: buni moliya menejeri qiladi. Oʻz shaxsiy pulingiz — «Xodim» maydonida.
## Sharh
- Doira: seyfda valyutalar boʻyicha nima bor, hammasi $ da. Boʻlakka bosing — summa va ulush. Kursi yoʻq valyuta alohida koʻrsatiladi.
- Uch raqam: «Seyfga qarzdor», «Kompaniya sizga qarzdor», «Tasdiqlashni kutmoqda». Bosing — aynan kim.
- «Eʼtibor talab qiladi»: yangi hisobot, muddati oʻtganlar, farqlar, yangi odamlar, hisobotdan keyingi tuzatishlar.
- Grafiklar: 30 kunlik qoldiq va hafta kunlari boʻyicha harakat.
## Siz nima qilasiz
- Moliya menejeri hisobotlari: «Eʼtibor talab qiladi» → «Yangi hisobot» yoki «Hisobotlar» yorligʻi. Excel va arxiv — «Excel arxivi» → «Yuklab olish» yoki «Ulashish».
- Yana → Limitlar → odamga bosing: $ dagi limit va oylik maosh. Oylikdan ortiq maosh odamning qarzi boʻladi va limitga kiradi.
- «+» → «CEO»: kassaga nima berganingiz yoki olganingiz — hissa, investitsiya, kompaniya qarzi, qaytarilmaydigan, qarzni qaytarish.
- Hisobotdan keyingi tuzatish: kartada «edi / boʻldi / sabab» koʻrinadi → «Tasdiqlash» yoki «Rad etish». «Tasdiqlash»dan keyin davr Excel i «versiya 2» boʻlib qayta yigʻiladi, eski versiya arxivda qoladi.
- Yangi odamlar: «Eʼtibor talab qiladi» → «Yangi odamlar», agar administrator CEO tasdiqlashini yoqqan boʻlsa.''',
    'admin': r'''## Administrator
- Odamlar: huquqlarni (Xodim, Moliya menejeri, CEO, Administrator) faqat siz tanlaysiz. Odamlarni moliya menejeri qoʻshadi, siz ham qoʻsha olasiz.
- Odam kartasida: ism, lavozim, huquqlar, holat, «Havola orqali taklif qilish», «Kirish berish».
- Kim onlayn va qachon aloqada boʻlgani koʻrinadi.
- Murojaatlar: hammadan savollar va xatolar. Javobni muallif koʻradi.
- Server: aloqa, sinxronlash, «Yangi odamlarni CEO tasdiqlaydi» sozlamasi, test maʼlumotlarini tozalash (faqat sinov davrida).
- Tekshiruv rejimi: ilova boshqa odam koʻzi bilan; har bir harakat sizniki sifatida yoziladi.''',
  },
};
