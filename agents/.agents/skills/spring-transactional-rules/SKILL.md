---
name: spring-transactional-rules
description: Spring Boot @Transactional rules and pitfalls. Use this skill whenever the user is writing, reviewing, debugging, or refactoring Java/Spring code that uses @Transactional, TransactionTemplate, transaction propagation, or the Saga pattern — even if they just mention "transaction" near a Spring project. Also use when the user asks why a transaction is silently committing, why a self-invocation did nothing, why a checked exception did not roll back, or why a connection pool is exhausted under load. Triggers on phrases like "@Transactional not working", "transaction didn't roll back", "self-invocation proxy", "rollbackFor", "readOnly transaction", "LazyConnectionDataSourceProxy", "transaction leak", "Hikari connection pool", and "retry inside transaction".
---

# Spring @Transactional Rules

Eight rules that catch the bugs that show up in production after a "works on my machine" deployment. Apply them whenever you write, edit, or review Spring transactional code, or when debugging a transaction-related incident.

The umbrella truth: **@Transactional only works on public methods called from outside the bean. Everything else is silently ignored.** Most of the rules below are special cases of that one.

---

## Rule 1 — Keep transactions short. DB operations only.

A @Transactional method holds a database connection for the **entire method**, not just during queries. If the method also calls an external API, sends an email, or uploads a file, the connection is pinned for that whole time. Under load the Hikari pool runs out and the app freezes.

**Don't**
```java
@Transactional
public OrderConfirmation placeOrder(OrderRequest req) {
    Order order = orderRepo.save(new Order(req));        // 5ms
    paymentGateway.charge(order.getTotal());             // 1200ms — HTTP
    emailService.send(order.getCustomerEmail(), order);  // 800ms — SMTP
    s3.uploadInvoicePdf(order.getInvoicePdf());          // 600ms — upload
    return new OrderConfirmation(order);
}
```

**Do** — DB inside @Transactional, I/O outside.
```java
public OrderConfirmation placeOrder(OrderRequest req) {
    Order order = txTemplate.execute(status -> orderRepo.save(new Order(req)));
    paymentGateway.charge(order.getTotal());
    emailService.send(order.getCustomerEmail(), order);
    s3.uploadInvoicePdf(order.getInvoicePdf());
    return new OrderConfirmation(order);
}
```

A drop-in fix without restructuring: wrap the datasource in `LazyConnectionDataSourceProxy` so the connection is only acquired on the first real JDBC call, not at transaction start.

---

## Rule 2 — Never call a @Transactional method from the same class.

Spring uses proxies. An internal `this.method()` call bypasses the proxy, so the annotation is invisible. No warning, no error — the method just runs without a transaction.

**Don't**
```java
@Service
public class OrderService {
    public void placeOrder(OrderRequest req) {
        validate(req);              // OK
        this.saveOrder(req);        // BYPASSES @Transactional
    }

    @Transactional
    public void saveOrder(OrderRequest req) { ... }
}
```

**Do** — split into two beans, or self-inject the proxy.
```java
@Service
public class OrderFacade {
    private final OrderWriter writer;
    public void placeOrder(OrderRequest req) { validate(req); writer.save(req); }
}

@Service
public class OrderWriter {
    @Transactional public void save(OrderRequest req) { ... }
}
```

Or self-inject: `@Resource private OrderService self;` then call `self.saveOrder(req)`. Bean splitting is usually clearer.

---

## Rule 3 — Use `rollbackFor = Exception.class` for critical operations.

@Transactional only rolls back on `RuntimeException` and `Error` by default. A checked exception like `PaymentException` propagates out, the proxy sees a normal return, and the transaction commits. Classic silent corruption: balance deducted, payment never went through.

**Don't**
```java
@Transactional
public void pay(Order order) throws PaymentException {
    wallet.debit(order.getTotal());
    if (!paymentGateway.charge(order)) {
        throw new PaymentException("declined");   // commits anyway!
    }
}
```

**Do**
```java
@Transactional(rollbackFor = Exception.class)
public void pay(Order order) throws PaymentException {
    wallet.debit(order.getTotal());
    if (!paymentGateway.charge(order)) {
        throw new PaymentException("declined");
    }
}
```

Cheaper than `rollbackFor = Exception.class` for hot paths: register your own checked business exceptions in `rollbackFor` (e.g. `rollbackFor = PaymentException.class`).

---

## Rule 4 — Don't catch exceptions inside @Transactional unless you re-throw.

If you swallow the exception, the proxy sees a normal return and commits. Use one of: let it propagate, re-throw after logging, or call `TransactionAspectSupport.currentTransactionStatus().setRollbackOnly()`.

**Don't**
```java
@Transactional
public void syncInventory(List<Item> items) {
    try {
        for (Item i : items) inventoryRepo.upsert(i);
    } catch (DataAccessException e) {
        log.warn("skipped item {}", e.getMessage());   // commits partial work
    }
}
```

**Do — option A:** let it propagate.
```java
@Transactional
public void syncInventory(List<Item> items) {
    for (Item i : items) inventoryRepo.upsert(i);  // throws -> rolls back
}
```

**Do — option B:** re-throw.
```java
@Transactional
public void syncInventory(List<Item> items) {
    try {
        for (Item i : items) inventoryRepo.upsert(i);
    } catch (DataAccessException e) {
        log.warn("skipped item {}", e.getMessage());
        throw e;   // proxy sees the throw -> rolls back
    }
}
```

**Do — option C:** mark rollback manually.
```java
@Transactional
public void syncInventory(List<Item> items) {
    try {
        for (Item i : items) inventoryRepo.upsert(i);
    } catch (DataAccessException e) {
        log.warn("skipped item {}", e.getMessage());
        TransactionAspectSupport.currentTransactionStatus().setRollbackOnly();
    }
}
```

---

## Rule 5 — Use `readOnly = true` on all read-only methods.

Tells Hibernate to skip dirty checking and the snapshot comparison, saving CPU and memory. Some proxies route `readOnly` to a read replica. **It does not block writes** — an explicit `save()` or `flush()` still goes through.

```java
@Transactional(readOnly = true)
public List<Order> findByCustomer(long customerId) {
    return orderRepo.findByCustomerId(customerId);
}
```

---

## Rule 6 — @Transactional only works on `public` methods.

The CGLIB / JDK proxy can only intercept public methods. On a `private`, `protected`, or package-private method the annotation does nothing. Spring won't warn you.

**Don't**
```java
@Service
public class ReportService {
    @Transactional
    private void generateMonthly() { ... }   // no-op annotation
}
```

**Do** — public method, or move to a separate bean (Rule 2).
```java
@Service
public class ReportService {
    public void generateMonthly() { doInTx(); }
    @Transactional public void doInTx() { ... }
}
```

---

## Rule 7 — Separate @Retryable and @Transactional into different beans.

When both are on the same method and a checked exception is thrown, the outer transaction commits before the retry fires. The retry then opens a new transaction and re-runs the deduction. Triple retry = triple deduction. Outer bean retries, inner bean transacts.

**Don't**
```java
@Service
public class PaymentService {
    @Retryable(retryFor = PaymentException.class, maxAttempts = 3)
    @Transactional
    public Receipt charge(Order order) throws PaymentException { ... }
}
```

**Do**
```java
@Service
public class PaymentFacade {
    private final PaymentTx tx;
    @Retryable(retryFor = PaymentException.class, maxAttempts = 3)
    public Receipt charge(Order order) throws PaymentException {
        return tx.charge(order);   // each retry opens a fresh tx
    }
}

@Service
public class PaymentTx {
    @Transactional(rollbackFor = Exception.class)
    public Receipt charge(Order order) throws PaymentException { ... }
}
```

---

## Rule 8 — Enable these two configs in every environment.

`application.yml`
```yaml
logging:
  level:
    org.springframework.transaction.interceptor: TRACE
spring:
  datasource:
    hikari:
      leak-detection-threshold: 15000   # ms; logs a full stack trace when a connection is held > this
```

`TRACE` shows when transactions start, commit, and roll back. `leak-detection-threshold` catches connection-held-too-long bugs from Rule 1. 15s is a safe default; tune down for tighter services.

---

## Multi-step / cross-service workflows

If a single transaction can't cover the work (e.g. it spans services, queues, or external APIs), @Transactional is the wrong tool. Two good alternatives:

- **`TransactionTemplate`** — programmatic, gives you explicit control over propagation, isolation, and rollback boundaries inside one method. Worth it when the @Transactional annotation gets too clever.
- **Saga pattern** — break the workflow into local transactions with compensating actions. Use when the steps cross service boundaries or when you need eventual consistency.

Pick **TransactionTemplate** for in-process complexity. Pick **Saga** when you leave the process.

---

## Quick review checklist

When writing or reviewing Spring transactional code, scan for these in order:

- [ ] Transaction boundary contains only DB work (Rule 1)
- [ ] @Transactional is on a public method (Rule 6)
- [ ] @Transactional method is called from a different bean (Rule 2)
- [ ] Critical methods declare `rollbackFor = Exception.class` or specific checked exceptions (Rule 3)
- [ ] Exceptions are not swallowed inside the boundary (Rule 4)
- [ ] Read-only methods declare `readOnly = true` (Rule 5)
- [ ] @Retryable lives outside @Transactional, in a different bean (Rule 7)
- [ ] TRACE logging and Hikari leak detection are enabled in every env (Rule 8)
- [ ] Cross-service workflows use TransactionTemplate or Saga, not @Transactional

If any box is unchecked, flag it before merging.
