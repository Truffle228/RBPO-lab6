# RBPO — Задание 6. Цепочка сертификатов и HTTPS

Spring Boot REST-сервис (продукты, задачи, релизы, проверки), работающий по HTTPS.
Главная `https://localhost:8443/` показывает, что соединение установлено по TLS (протокол и шифр).

## Цепочка сертификатов

```
RBPO Root CA                         (корневой, выдан курсом)
└── RBPO Issuing CA                  (промежуточный, courseca.p12, alias courseca)
    └── Salikov Intermediate CA 24077  (собственный промежуточный CA, EC P-384)
        └── CN=localhost             (собственный TLS-сертификат, EC P-256)
```

| Сертификат | Ключевые расширения | Срок |
|---|---|---|
| Salikov Intermediate CA | `BasicConstraints: critical, CA:true, pathlen:0`; `KeyUsage: critical, keyCertSign, cRLSign` | до 3 лет, но не дольше издателя (фактически 51 дн., до 19.01.2027) |
| localhost | `BasicConstraints: critical, CA:false`; `KeyUsage: critical, digitalSignature`; `EKU: serverAuth`; `SAN: DNS:localhost, IP:127.0.0.1, IP:::1` | до 1 года, но не дольше своего CA (51 дн.) |

Отпечатки SHA-256 выданных курсом сертификатов (сверяются скриптом автоматически):

- RBPO Root CA: `9A:D6:EC:24:B4:E6:18:A8:2C:4B:F7:E1:9C:8A:F3:F4:E0:22:68:03:A3:97:74:5C:98:79:F7:DC:06:11:36:DF`
- RBPO Issuing CA: `CB:5A:38:65:37:04:ED:D8:FA:96:4E:89:7E:FE:53:C4:9C:BD:1B:5C:C4:E2:88:F3:73:0F:92:FB:FC:76:E6:7F`

## 1. Создание цепочки

Положить материалы курса в `certs/`:

- `certs/root-ca.crt` — корневой сертификат;
- `certs/courseca.p12` — хранилище промежуточного CA (пароль `courseCAPass`).

```bash
STUDENT_ID=24077 ./scripts/gen-certs.sh
```

Скрипт (`keytool` + `openssl` для проверки):

1. проверяет SHA-256 отпечатки Root CA и Issuing CA;
2. генерирует ключ собственного CA, создаёт CSR и подписывает его ключом `courseca`;
3. генерирует ключ сервера, создаёт CSR и подписывает его собственным CA;
4. собирает `certs/out/server.p12` с полной цепочкой и проверяет её через `openssl verify`.

Закрытые ключи (`*.p12`, `certs/out/`) в git не попадают.

## 2. TLS в Spring Boot

`src/main/resources/application.properties`:

```properties
server.port=${SERVER_PORT:8443}
server.ssl.enabled=true
server.ssl.bundle=server-tls
server.ssl.enabled-protocols=TLSv1.3,TLSv1.2
spring.ssl.bundle.jks.server-tls.keystore.location=${SSL_KEYSTORE:file:certs/out/server.p12}
spring.ssl.bundle.jks.server-tls.keystore.type=PKCS12
spring.ssl.bundle.jks.server-tls.keystore.password=${SSL_KEYSTORE_PASSWORD:serverTlsPass}
spring.ssl.bundle.jks.server-tls.key.alias=salikov-tls
```

Запуск: `./mvnw spring-boot:run`. В логе должно быть `Tomcat started on port 8443 (https)`.

Проверка:

```bash
curl -v --cacert certs/out/rbpo-root-ca.crt https://localhost:8443/
curl --cacert certs/out/rbpo-root-ca.crt https://localhost:8443/api/software-products
openssl s_client -connect localhost:8443 -CAfile certs/out/rbpo-root-ca.crt -showcerts </dev/null
```

## 3. Корневой сертификат в доверенных

```bash
sudo apt install libnss3-tools   # certutil
./scripts/trust-root.sh
```

Скрипт добавляет RBPO Root CA в системное хранилище (`update-ca-certificates`), в NSS-базу
Chrome/Opera (`~/.pki/nssdb`) и в профили Firefox. После перезапуска браузера
`https://localhost:8443/` открывается без предупреждений.

Вручную: Firefox → Настройки → Приватность и защита → Сертификаты → Просмотр сертификатов →
Центры сертификации → Импортировать `certs/out/rbpo-root-ca.crt` → «Доверять при идентификации веб-сайтов».

Postman: коллекция `RBPO-lab6.postman_collection.json` (baseUrl `https://localhost:8443`);
в Settings → Certificates → CA certificates указать `certs/out/rbpo-root-ca.crt`.

## Критерии оценивания и где что смотреть

| Критерий | Баллы | Чем подтверждается |
|---|---|---|
| Цепочка продолжается от выданных CA, ≥ 4 узлов | 2 | `openssl s_client -showcerts` показывает 4 сертификата: localhost → Salikov CA → RBPO Issuing CA → RBPO Root CA |
| Корневой сертификат в доверенных, браузер без ошибок | 1 | `scripts/trust-root.sh`, замок в браузере на `https://localhost:8443` |
| Проект работает по HTTPS | 1 | лог `Tomcat started on port 8443 (https)`, запросы Postman |
| Объяснить выпуск цепочки | 3 | раздел «Как выпущена цепочка» ниже |
| Отличия сертификатов разного уровня | 3 | раздел «Чем отличаются сертификаты» ниже |

## Как выпущена цепочка (для защиты)

1. **Проверка доверия к исходным данным.** Сверил SHA-256 отпечатки `RBPO Root CA` и `RBPO Issuing CA`
   с опубликованными — так убеждаемся, что файлы не подменены. `openssl verify` подтверждает, что
   Issuing CA подписан Root CA.
2. **Ключ собственного CA.** `keytool -genkeypair` создаёт пару ключей EC P-384 и временный
   самоподписанный сертификат с моим DN (`CN=Salikov Intermediate CA <№ билета>`).
3. **Запрос на сертификат (CSR).** `keytool -certreq` формирует PKCS#10-запрос: открытый ключ + DN,
   подписанные моим закрытым ключом (доказательство владения ключом). Закрытый ключ никуда не передаётся.
4. **Подпись CSR вышестоящим CA.** `keytool -gencert` с ключом `courseca` из `courseca.p12`
   выпускает сертификат: Issuer = RBPO Issuing CA, расширения
   `BasicConstraints: CA:true, pathlen:0` и `KeyUsage: keyCertSign, cRLSign`.
   Это и делает мой сертификат удостоверяющим центром.
5. **Импорт ответа.** `keytool -importcert` заменяет самоподписанный сертификат в моём хранилище
   на полученную цепочку (мой CA → Issuing → Root). Для проверки цепочки Root предварительно
   импортирован как доверенный.
6. **Конечный сертификат.** Те же шаги для сервера: ключ EC P-256, CSR с SAN, подпись уже **моим** CA
   с расширениями `CA:false`, `KeyUsage: digitalSignature`, `EKU: serverAuth`,
   `SAN: DNS:localhost, IP:127.0.0.1, ::1`.
7. **Хранилище для Tomcat.** `server.p12` содержит закрытый ключ сервера и полную цепочку —
   сервер отдаёт её клиенту при TLS-рукопожатии, клиенту достаточно доверять только Root CA.
8. **Сроки.** Сертификат не может жить дольше издателя: скрипт ограничивает срок датой окончания
   RBPO Issuing CA (19.01.2027).

## Чем отличаются сертификаты (для защиты)

| | Root CA | Issuing CA (курс) | Мой промежуточный CA | Конечный (TLS) |
|---|---|---|---|---|
| Кем подписан | сам собой (Subject = Issuer) | Root CA | RBPO Issuing CA | моим CA |
| `BasicConstraints` | CA:true, pathlen:2 | CA:true, pathlen:1 | CA:true, pathlen:0 | CA:false |
| `KeyUsage` | keyCertSign | keyCertSign | keyCertSign, cRLSign | digitalSignature |
| `ExtendedKeyUsage` | — | — | — | serverAuth |
| `SubjectAltName` | — | — | — | DNS:localhost, IP |
| Ключ | RSA 4096 | RSA 4096 | EC P-384 | EC P-256 |
| Назначение | якорь доверия, ставится в доверенные вручную | выпуск сертификатов CA студентов | выпуск конечных сертификатов | аутентификация сервера в TLS |

- **Корневой** — якорь доверия. Его подпись нельзя проверить «выше», поэтому доверие к нему
  устанавливается вне протокола: добавлением в хранилище ОС/браузера и сверкой отпечатка.
  Ключ держат офлайн, сертификат живёт долго.
- **Промежуточные** — защищают корневой ключ: повседневные подписи делает промежуточный CA,
  его можно отозвать, не трогая корень. `pathlen` ограничивает глубину: у Root 2 → Issuing 1 →
  у моего CA 0, то есть он может выпускать только конечные сертификаты, но не другие CA.
- **Конечный** — не может подписывать сертификаты (`CA:false`), привязан к имени сервиса через SAN
  (браузеры проверяют именно SAN, а не CN) и к назначению через EKU `serverAuth`. Срок короткий.
- **Проверка цепочки клиентом:** от конечного вверх проверяются подписи каждым издателем, сроки,
  `BasicConstraints`/`pathlen`, `KeyUsage`, совпадение имени хоста с SAN, и что последний
  сертификат — доверенный корень.
