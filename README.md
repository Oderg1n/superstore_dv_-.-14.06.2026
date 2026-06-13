# Data Vault 2.0 для Superstore Dataset

Проект реализует архитектуру Data Vault 2.0 для аналитического хранилища данных на примере набора данных Superstore.

в файле `superstore_creation.sql` можно посмотреть DDL SQL-код для создания таблиц Data Vault . 

**Важно** для выполнения задания я воспользовалась SQlite, т.к. с авторизацией в Докере возникли проблемы. 
Фаервол блокирует доступ к авторизации, так что я приняла решение на SQLite, потому что практически все запросы можно потом перенести на Гринплам или Клик.

### Ограничения SQLite
- Однопоточность при записи 
- Нет встроенного распределения по узлам

## Структура Data Vault

### Хабы
Ключевые сущности бизнеса:
- `h_customer` - Клиенты (Consumer, Corporate, Home Office)
- `h_location` - Географические локации (город, штат, почтовый индекс)
- `h_product` - Товары (категория, подкатегория)
- `h_order_header` - Заголовки заказов
- `h_shipment_mode` - Способы доставки (First Class, Second Class, Standard Class, Same Day)

### Связи
Отношения между сущностями:
- `l_customer_location` - Связь клиент-локация
- `l_customer_product` - История покупок клиентом товаров
- `l_order_customer_product_location` - Полный контекст транзакции продажи

### Спутники
Изменяющиеся атрибуты с историей версий:
- `s_location_details` - Детали локации
- `s_customer_details` - Сегмент клиента
- `s_product_details` - Классификация товара
- `s_shipment_mode_details` - Описание доставки
- `s_order_header_details` - Статус заказа
- `s_order_line_metrics` - Финансовые показатели (Sales, Quantity, Discount, Profit)