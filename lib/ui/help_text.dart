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
- Вопрос или ошибка в приложении: Ещё → Обращение к администратору.
- Связь (вкладка внизу): CEO, финансовый менеджер и администратор — кто онлайн, звонок кнопкой «1» или «2», чат в WhatsApp или Telegram, imo. Свои мессенджеры добавьте сами: «+» у своего имени.''',
    'employee': r'''## Сотрудник
На главной — «Мой долг», «Подотчёт» и две кнопки: «Диктофон» и «Записать». Пока заявку не подтвердили, она «ждёт подтверждения».
- «Записать» → «Себе»: «Беру в долг» (сумма и срок возврата), «Возвращаю» долг или «Зарплата».
- «Записать» → «Не себе» → «Взял» → «На работу»: «Чек сейчас» — сразу расход компании; «Чек потом» — подотчёт, висит на вас до отчёта.
- «Не себе» → «Взял» → «Для другого»: для CEO и семьи — без долга; для коллеги — долг ляжет на него, когда он нажмёт «Подтверждаю: получил».
- «Не себе» → «Положил»: «Остаток с работы» (выберите расход — сумма подставится сама), «Выручка» или «Другое».
- Везде есть «Контекст» и «+ пункт»: что купили и почём. Если сдачу принесли сразу со списком — под суммой покупок нажмите «Вернули сразу», расход закроется одной записью. Серая стрелка у записи открывает связанную операцию (расход ↔ возврат, исправление, обмен).
- Отчёт по подотчёту: нажмите плитку «Подотчёт» → сколько потратили по чеку и сколько вернули. Без фото чека отчёт не сохранится.
- «Зарплата»: ЗП из сейфа засчитывается в оклад месяца. Всё, что сверх оклада, станет личным долгом.
- Валюта в формах — манат или доллар.
- «Не себе» → «Взял» → «На обмен»: деньги висят на вас, пока не вернёте обменянное: «Положил» → «С обмена». Курс сделки посчитается сам; если он сильно отличается от курса терминала, менеджер увидит это при подтверждении.
- «Мои заявки»: те же кнопки «Себе» и «Не себе», ниже список — дата, время, сумма. Нажмите строку — подробности.
## Диктофон
Нет времени заполнять поля — «Диктофон» → микрофон, наговорите до 15 секунд (до 5 записей), выберите «Взял» или «Положил», введите сумму → «Отправить». Заявка уйдёт как «не оформлено», сумма сразу учтётся. Запись остаётся только в вашем телефоне. Позже нажмите «Дооформить».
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
- «Касса»: «Принял в кассу» (выручка, от CEO, из другой кассы), «Выдал CEO», «Обмен», «Зарплата».
- Заявки: сверху «Сводка» — ждут подтверждения, просрочки, подотчёт без отчёта, остаток расхода, ЗП без оклада, пересчёт, долг компании CEO. Ниже заявки: «Подтвердить» или «На уточнение» с вопросом. «Не оформлено» → «Напомнить оформить».
- Ещё → Пересчёт сейфа: введите факт и сверьте с расчётом.
- Журнал: поиск и фильтры по всем записям.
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
- Новые люди: «Требует внимания» → «Новые люди», если администратор включил утверждение CEO.
- Ещё → Учётный курс: по нему считается расчётная (оранжевая) сумма в $. Курс дня менеджера на неё не влияет — сумма меняется только от движения денег или когда вы меняете учётный курс. В обзоре видно, как менялся курс дня.''',
    'admin': r'''## Администратор
- Вкладка «Люди»: список со статусом — онлайн или когда был на связи.
- Ещё → Права доступа: права (Сотрудник, Финансовый менеджер, CEO, Администратор) выбираете только вы. В карточке человека: имя, должность, права, статус, «Пригласить по ссылке», «Выдать вход». Новых сотрудников добавляет финансовый менеджер.
- Связь: номера телефонов CEO, менеджера и администратора вносите вы — вкладка «Связь» → «+» у человека.
- Обращения: вопросы и ошибки от всех. Ответ увидит автор.
- Сервер: связь, синхронизация, настройка «Новых людей утверждает CEO», сброс тестовых данных (только в тестовый период).
- Ещё → Режим проверки: приложение глазами другого человека; каждое действие записывается как ваше.''',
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
- Sorag ýa-da programmadaky ýalňyşlyk: Ýene → Administratora ýüzlenme.
- Habarlaşmak (aşakdaky bölüm): CEO, maliýe menejeri we administrator — kim onlaýn, «1» ýa-da «2» düwmesi bilen jaň, WhatsApp ýa-da Telegram-da söhbetdeşlik, imo. Öz messenjerleriňizi özüňiz goşuň: adyňyzyň ýanyndaky «+».''',
    'employee': r'''## Işgär
Baş sahypada — «Meniň bergim», «Hasabat puly» we iki düwme: «Diktofon» we «Ýaz». Haýyş tassyklanýança «tassyklanmagyna garaşýar».
- «Ýaz» → «Özüme»: «Karz alýaryn» (mukdar we gaýtarmak möhleti), bergini «Gaýtarýaryn» ýa-da «Aýlyk».
- «Ýaz» → «Özüme däl» → «Aldy» → «Iş üçin»: «Çek häzir» — şol bada kompaniýanyň çykdajysy; «Çek soňra» — hasabat puly, hasabata çenli siziň üstüňizde.
- «Özüme däl» → «Aldy» → «Başga biri üçin»: CEO we maşgalasy üçin — bergisiz; kärdeş üçin — ol «Tassyklaýaryn: aldym» basanda bergi onuň üstüne geçer.
- «Özüme däl» → «Goýdy»: «Işden galyndy» (çykdajyny saýlaň — mukdar özi goýlar), «Girdeji» ýa-da «Başga».
- Hemme ýerde «Kontekst» we «+ bölüm» bar: näme satyn alyndy we näçä. Galyndyny sanaw bilen bile getiren bolsalar — satyn alnanlaryň jeminiň aşagynda «Şol bada gaýtardy» basyň, çykdajy bir ýazgy bilen ýapylar. Ýazgynyň ýanyndaky çal ok bagly amaly açýar (çykdajy ↔ gaýtarym, düzediş, çalyşmak).
- Hasabat puly boýunça hasabat: «Hasabat puly» plitkasyna basyň → çek boýunça näçe harçlandy we näçe gaýtaryldy. Çegiň suraty bolmasa hasabat ýazylmaz.
- «Aýlyk»: seýfden alnan aýlyk aýyň aýlyk mukdaryna goşulýar. Artygy şahsy bergi bolar.
- Formalarda walýuta — manat ýa-da dollar.
- «Özüme däl» → «Aldy» → «Çalyşmaga»: çalşylany gaýtarýançaňyz pul siziň üstüňizde: «Goýdy» → «Çalyşmakdan». Geleşigiň kursy özi hasaplanar; terminalyň kursundan ep-esli tapawutlansa, menejer tassyklanda görer.
- «Meniň haýyşlarym»: şol «Özüme» we «Özüme däl» düwmeleri, aşakda sanaw — sene, wagt, mukdar. Setire basyň — jikme-jiklikler.
## Diktofon
Meýdançalary doldurmaga wagt ýok bolsa — «Diktofon» → mikrofon, 15 sekunda çenli aýdyň (5 ýazga çenli), «Aldy» ýa-da «Goýdy» saýlaň, mukdary giriziň → «Iber». Haýyş «doly resmileşdirilmedi» bolup gider, mukdar şol bada hasaba alnar. Ýazgy diňe siziň telefonyňyzda galýar. Soňra «Doly resmileşdir» basyň.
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
- «Kassa»: «Kassa kabul etdi» (girdeji, CEO-dan, başga kassadan), «CEO-a berdi», «Çalyşmak», «Aýlyk».
- Haýyşlar: ýokarda «Jemleme» — tassyklanmagyna garaşýanlar, möhleti geçenler, hasabatsyz hasabat puly, çykdajynyň galyndysy, aýlyk mukdary bellenmedik aýlyk, gaýtadan sanamak, kompaniýanyň CEO-a bergisi. Aşakda haýyşlar: «Tassykla» ýa-da sorag bilen «Düşündirmäge». «Doly resmileşdirilmedi» → «Resmileşdirmegi ýatlat».
- Ýene → Seýfi gaýtadan sanamak: hakykaty girizip, hasap bilen deňeşdiriň.
- Žurnal: ähli ýazgylar boýunça gözleg we süzgüçler.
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
- Täze adamlar: «Üns beriň» → «Täze adamlar», eger administrator CEO tassyklamagyny açan bolsa.
- Ýene → Hasap kursy: mämişi «≈ jem $» şol kurs boýunça hasaplanýar. Menejeriň günüň kursy oňa täsir etmeýär — jem diňe pul hereketinden ýa-da siz hasap kursuny üýtgedeniňizde üýtgeýär. Synda günüň kursunyň nähili üýtgändigi görünýär.''',
    'admin': r'''## Administrator
- «Adamlar» bölümi: ýagdaýy bilen sanaw — onlaýn ýa-da haçan aragatnaşykda bolandygy.
- Ýene → Elýeterlilik hukuklary: hukuklary (Işgär, Maliýe menejeri, CEO, Administrator) diňe siz saýlaýarsyňyz. Adamyň kartasynda: ady, wezipesi, hukuklary, ýagdaýy, «Salgy arkaly çagyr», «Giriş ber». Täze işgärleri maliýe menejeri goşýar.
- Habarlaşmak: CEO-nyň, menejeriň we administratoryň telefon belgilerini siz girizýärsiňiz — «Habarlaşmak» bölümi → adamyň ýanyndaky «+».
- Ýüzlenmeler: hemmeleriň soraglary we ýalňyşlyklary. Jogaby awtor görer.
- Serwer: aragatnaşyk, sinhronlamak, «Täze adamlary CEO tassyklaýar» sazlamasy, synag maglumatlaryny arassalamak (diňe synag döwründe).
- Ýene → Barlag tertibi: programma başga adamyň gözi bilen; her hereket siziňki hökmünde ýazylýar.''',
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
- A question or an app error: More → Request to administrator.
- Contacts (tab at the bottom): CEO, Cash Manager and administrator — who is online, a call with the «1» or «2» button, a chat in WhatsApp or Telegram, imo. Add your own messengers yourself: «+» next to your name.''',
    'employee': r'''## Employee
Home shows «My debt», «Advance» and two buttons: «Voice recorder» and «Record». Until a request is confirmed, it is «awaiting confirmation».
- «Record» → «For myself»: «Borrowing» (amount and repay-by date), «Repaying» a debt, or «Salary».
- «Record» → «Not for myself» → «Took» → «For work»: «Receipt now» — a company expense right away; «Receipt later» — an advance that stays on you until you report.
- «Not for myself» → «Took» → «For someone else»: for the CEO and family — no debt; for a colleague — the debt goes to them once they tap «I confirm: received».
- «Not for myself» → «Put in»: «Remainder from work» (pick the expense — the amount fills in), «Revenue» or «Other».
- Every form has «Context» and «+ item»: what was bought and for how much. If the change came back together with the list — tap «Returned right away» under the purchases total, and the expense closes in one record. The grey arrow by a record opens the linked operation (expense ↔ return, correction, exchange).
- Advance report: tap the «Advance» tile → how much was spent by receipt and how much returned. Without a receipt photo the report won't save.
- «Salary»: salary from the safe counts toward the month's salary amount. Anything above it becomes a personal debt.
- Currency in forms — manat or dollar.
- «Not for myself» → «Took» → «For exchange»: the money stays on you until you return what you got: «Put in» → «From exchange». The deal rate is calculated automatically; if it differs a lot from the terminal rate, the manager sees it when confirming.
- «My requests»: the same «For myself» and «Not for myself» buttons, below a list — date, time, amount. Tap a row for details.
## Voice recorder
No time for fields — «Voice recorder» → microphone, speak up to 15 seconds (up to 5 recordings), choose «Took» or «Put in», enter the amount → «Send». The request goes as «not completed», the amount is counted right away. The recording stays only on your phone. Later tap «Complete».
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
- «Cash desk»: «Received into cash» (revenue, from CEO, from another safe), «Paid out to CEO», «Exchange», «Salary».
- Requests: on top the «Summary» — awaiting confirmation, overdue, advances without a report, expense remainders, salary without a set amount, recount, company's debt to the CEO. Below, requests: «Confirm» or «Ask to clarify» with a question. «Not completed» → «Remind to complete».
- More → Safe recount: enter the actual amount and compare.
- Journal: search and filters across all records.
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
- New people: «Needs attention» → «New people», if the administrator turned on CEO approval.
- More → Accounting rate: the orange estimated total in $ uses it. The manager's daily rate does not affect it — the total changes only with money movement or when you change the accounting rate. The overview shows how the daily rate changed.''',
    'admin': r'''## Administrator
- «People» tab: a list with status — online or when last connected.
- More → Access rights: only you choose rights (Employee, Cash Manager, CEO, Administrator). In a person's card: name, position, rights, status, «Invite by link», «Issue sign-in». New employees are added by the Cash Manager.
- Contacts: you enter the phone numbers of the CEO, manager and administrator — «Contacts» tab → «+» next to the person.
- Requests to admin: questions and errors from everyone. The author sees the reply.
- Server: connection, sync, the «New people are approved by the CEO» setting, test data reset (test period only).
- More → Test mode: the app through someone else's eyes; every action is recorded as yours.''',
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
- Savol yoki ilovadagi xato: Yana → Administratorga murojaat.
- Aloqa (pastdagi boʻlim): CEO, moliya menejeri va administrator — kim onlayn, «1» yoki «2» tugmasi bilan qoʻngʻiroq, WhatsApp yoki Telegram da chat, imo. Oʻz messenjerlaringizni oʻzingiz qoʻshing: ismingiz yonidagi «+».''',
    'employee': r'''## Xodim
Bosh sahifada — «Mening qarzim», «Hisobdor» va ikki tugma: «Diktofon» va «Yozish». Soʻrov tasdiqlanmaguncha u «tasdiqlashni kutmoqda».
- «Yozish» → «Oʻzimga»: «Qarzga olaman» (summa va qaytarish muddati), qarzni «Qaytaraman» yoki «Maosh».
- «Yozish» → «Oʻzimga emas» → «Oldi» → «Ish uchun»: «Chek hozir» — darhol kompaniya xarajati; «Chek keyin» — hisobdor pul, hisobotgacha sizda turadi.
- «Oʻzimga emas» → «Oldi» → «Boshqa odam uchun»: CEO va oilasi uchun — qarzsiz; hamkasb uchun — u «Tasdiqlayman: oldim» ni bosganda qarz unga oʻtadi.
- «Oʻzimga emas» → «Qoʻydi»: «Ishdan qoldiq» (xarajatni tanlang — summa oʻzi qoʻyiladi), «Tushum» yoki «Boshqa».
- Hamma joyda «Kontekst» va «+ band» bor: nima va qanchaga sotib olindi. Qaytimni roʻyxat bilan birga olib kelishsa — xaridlar summasi ostida «Darhol qaytarildi» ni bosing, xarajat bitta yozuv bilan yopiladi. Yozuv yonidagi kulrang strelka bogʻliq amalni ochadi (xarajat ↔ qaytarish, tuzatish, almashtirish).
- Hisobdor pul boʻyicha hisobot: «Hisobdor» plitkasini bosing → chek boʻyicha qancha sarflandi va qancha qaytarildi. Chek suratisiz hisobot saqlanmaydi.
- «Maosh»: seyfdan olingan maosh oyning maosh miqdoriga hisoblanadi. Undan ortigʻi shaxsiy qarz boʻladi.
- Formalarda valyuta — manat yoki dollar.
- «Oʻzimga emas» → «Oldi» → «Almashtirishga»: almashtirilganini qaytarmaguningizcha pul sizda turadi: «Qoʻydi» → «Almashtirishdan». Bitim kursi oʻzi hisoblanadi; terminal kursidan ancha farq qilsa, menejer tasdiqlashda koʻradi.
- «Mening soʻrovlarim»: oʻsha «Oʻzimga» va «Oʻzimga emas» tugmalari, pastda roʻyxat — sana, vaqt, summa. Qatorni bosing — tafsilotlar.
## Diktofon
Maydonlarni toʻldirishga vaqt yoʻq boʻlsa — «Diktofon» → mikrofon, 15 soniyagacha gapiring (5 tagacha yozuv), «Oldi» yoki «Qoʻydi» ni tanlang, summani kiriting → «Yuborish». Soʻrov «toʻliq rasmiylashtirilmagan» boʻlib ketadi, summa darhol hisobga olinadi. Yozuv faqat telefoningizda qoladi. Keyin «Toʻldirish» ni bosing.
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
- «Kassa»: «Kassaga qabul qildi» (tushum, CEO dan, boshqa kassadan), «CEO ga berdi», «Almashtirish», «Maosh».
- Soʻrovlar: tepada «Xulosa» — tasdiqlashni kutayotganlar, muddati oʻtganlar, hisobotsiz hisobdor pul, xarajat qoldigʻi, oylik belgilanmagan maosh, qayta sanash, kompaniyaning CEO ga qarzi. Pastda soʻrovlar: «Tasdiqlash» yoki savol bilan «Aniqlashtirishga». «Toʻliq rasmiylashtirilmagan» → «Toʻldirishni eslatish».
- Yana → Seyfni qayta sanash: haqiqiy summani kiritib, hisob bilan solishtiring.
- Jurnal: barcha yozuvlar boʻyicha qidiruv va filtrlar.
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
- Yangi odamlar: «Eʼtibor talab qiladi» → «Yangi odamlar», agar administrator CEO tasdiqlashini yoqqan boʻlsa.
- Yana → Hisob kursi: toʻq sariq «≈ jami $» shu kurs boʻyicha hisoblanadi. Menejerning kunlik kursi unga taʼsir qilmaydi — jami faqat pul harakatidan yoki siz hisob kursini oʻzgartirganingizda oʻzgaradi. Sharhda kunlik kurs qanday oʻzgargani koʻrinadi.''',
    'admin': r'''## Administrator
- «Odamlar» boʻlimi: holati bilan roʻyxat — onlayn yoki qachon aloqada boʻlgani.
- Yana → Kirish huquqlari: huquqlarni (Xodim, Moliya menejeri, CEO, Administrator) faqat siz tanlaysiz. Odam kartasida: ism, lavozim, huquqlar, holat, «Havola orqali taklif qilish», «Kirish berish». Yangi xodimlarni moliya menejeri qoʻshadi.
- Aloqa: CEO, menejer va administrator telefon raqamlarini siz kiritasiz — «Aloqa» boʻlimi → odam yonidagi «+».
- Murojaatlar: hammaning savollari va xatolari. Javobni muallif koʻradi.
- Server: aloqa, sinxronlash, «Yangi odamlarni CEO tasdiqlaydi» sozlamasi, test maʼlumotlarini tozalash (faqat test davrida).
- Yana → Tekshiruv rejimi: ilova boshqa odam koʻzi bilan; har bir harakat sizniki sifatida yoziladi.''',
  },
};
