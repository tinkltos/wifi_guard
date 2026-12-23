# Wi-Fi Guard

## [⬇ macOS — завантажити застосунок](https://github.com/tinkltos/wifi_guard/releases/latest/download/Wi-Fi-Guard-macOS.zip)

Готовий універсальний архів для Apple Silicon та Intel (macOS 13+). Розпакуйте і перемістіть Wi-Fi Guard.app до «Програми». Застосунок має локальний ad-hoc підпис, але не підписаний Developer ID і не нотаризований Apple. Якщо macOS не дозволяє його відкрити, не вимикайте Gatekeeper; за потреби зберіть перевірений вихідний код локально за інструкціями нижче. WARP встановлюється окремо.

Невеликий застосунок для рядка меню macOS 13+. Інтерфейс українською. Працює локально без облікового запису Guard, сервера, аналітики й сторонніх бібліотек.

## Перший запуск

1. Встановіть [офіційний Cloudflare WARP для macOS](https://developers.cloudflare.com/warp-client/get-started/macos/). Відкрийте його, завершіть початкове налаштування й погодьтеся на конфігурацію VPN, якщо хочете використовувати сервіс. Guard нічого не завантажує.
2. У **Системні параметри → Мережа → Брандмауер** увімкніть брандмауер. Відкрийте **Параметри** й увімкніть [режим невидимості](https://support.apple.com/guide/mac-help/mh17133/mac). Підтвердьте зміни в macOS, якщо буде запит. Guard лише читає ці два стани.
3. Відкрийте **Wi-Fi Guard.app**, натисніть щит угорі екрана. Кнопка **Захистити з’єднання** переводить WARP у режим трафіку й DNS за потреби та підключає його. Це спрямовує трафік через Cloudflare і може змінити попередній режим WARP. Якщо повний тунель уже працює, кнопка неактивна. Для повторної перевірки є **Перевірити зараз**.
4. За бажанням натисніть **Сповіщати про втрату захисту** та дозвольте локальні сповіщення. Їх можна вимкнути в тому самому меню. Доставка залежить від дозволів macOS і режиму зосередження.

## Що означає щит

- **Перевірено** — Wi-Fi має розпізнане сучасне шифрування, обидва параметри брандмауера увімкнені, WARP повідомляє про справне підключення в режимі трафіку та DNS.
- **Ризик** — мережа відкрита або зі слабким шифруванням і немає підтвердження повного WARP. Призупиніть важливі дії та перевірте підключення.
- **Увага** — решта випадків, зокрема відкрита мережа навіть із WARP, вимкнена опція, невідомий стан, відсутність Wi-Fi чи збій команди.

Якщо WARP ще підключається, зачекайте. При помилці відкрийте офіційний клієнт і перевірте його стан. Guard не відключає WARP, не обходить обмеження адміністратора й не повторює зміни автоматично. Якщо зміна режиму вдалася, а підключення ні, новий режим може залишитися.

Guard читає стан клієнта та [режим WARP](https://developers.cloudflare.com/cloudflare-one/troubleshooting/warp-client/). Він не перевіряє маршрути пакетів, винятки тунелю чи витоки DNS. Режим Warp використовує звичайне проксіювання DNS і сам собою не означає DNS-over-HTTPS. WARP не змінює шифрування Wi-Fi. Брандмауер обмежує вхідні з’єднання, режим невидимості зменшує видимість Mac. Немає гарантії ізоляції, анонімності, безпеки сайтів чи автоматичного блокування інтернету при обриві VPN.

## Інтерфейс

У рядку меню щит і маленька точка праворуч: зелена — перевірено, жовта — увага або перевірка, червона — ризик. Підказка описує стан. Панель обмежена видимою областю екрана, довші відомості прокручуються. Натисніть щит повторно або кнопку закриття, щоб сховати панель.

## Робота й приватність

Guard реагує на зміни мережевого шляху, локальні події перепідключення інтерфейсу й пробудження Mac та перевіряє стан приблизно раз на 45 секунд як запасний варіант, поки працює. Після мережевої події точка жовта до нової перевірки. Значення конфігурації та ідентифікатори мереж не читаються через підписку на події. Перевірки виконуються послідовно у фоновій черзі з лімітом 3 секунди на команду. Короткі обриви між перевірками або під час сну можна пропустити. Перша перевірка задає початковий стан. Сповіщення можливе при втраті підтвердженого захисту або переході до ризику, максимум одне за 5 хвилин.

CoreWLAN надає ім’я стандартного інтерфейсу Wi-Fi. З ipconfig getsummary читається лише поле Security. Інші джерела — socketfilterfw та warp-cli в /Applications/Cloudflare WARP.app/Contents/Resources/. Нерозпізнаний формат, недоступний інтерфейс чи помилка можуть дати невідомий стан. Guard не сканує мережу, не перехоплює трафік, не виконує власних зовнішніх запитів і не записує вивід команд, адреси чи ідентифікатори мережі. Зберігається вибір сповіщень. WARP працює окремо за правилами Cloudflare.

**Вийти** припиняє перевірки та сповіщення. Автозапуск не налаштовується. Для видалення закрийте Guard і перемістіть застосунок у Смітник. WARP і параметри macOS залишаться в поточному стані.

## Local build and verification

On the target Mac, install Apple's Xcode Command Line Tools with a recent Swift compiler and macOS SDK. From this source directory in native Terminal, run the following commands. The build targets the current architecture (arm64 on Apple Silicon, x86_64 on Intel). Avoid Rosetta for an arm64 build.

```sh
./build.sh test
./build.sh
open "build/Wi-Fi Guard.app"
```

The test executable uses fixtures, a fake WARP runner and harmless local subprocesses for timeout and exit checks. To run a one-shot read-only check instead of leaving the utility running, use the bundled executable below. It opens the real popover, prints only categories and the popover result, and exits. This mode skips monitoring, consent and action handlers.

```sh
"build/Wi-Fi Guard.app/Contents/MacOS/WiFiGuard" --check
```

The script verifies an ad-hoc signature with codesign. This local build has no Developer ID signature or Apple notarization. Gatekeeper may block a transferred copy. Build from reviewed source on the destination Mac. For distribution, sign with Developer ID Application and hardened runtime, notarize with Apple, staple and verify the release. Keep Gatekeeper enabled.

Універсальна збірка: `./build.sh universal`. Локальні пакети та бінарні файли ігноруються Git.
