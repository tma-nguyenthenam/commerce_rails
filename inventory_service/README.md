# Inventory Service

Kafka path: `/opt/kafka/`

Create new database:
```sql
CREATE DATABASE inventory OWNER commerce;
```

#### Sinatra ActiveRecord Extension

Check ActiveRecord db commands: `bundle exec rake -T`

Run migration: `bundle exec rake db:migrate`