extends RefCounted
# What the office screen offers while the truck is parked at a depot: pages of rows, and what choosing a row does. Only
# words and rules, no drawing, so the tests can run it; core/office_panel.gd shows it. Every row is
# {"text", "right", "note", "act", "arg", "on"}: `act` is "" for a row that only informs, `on` false when it is refused.

const Money = preload("res://core/money.gd")

const PAGES := ["Orders", "Your trucks", "Truck market", "Company", "Accounts"]

static func _row(text: String, right := "", note := "", act := "", arg: Variant = "", on := true) -> Dictionary:
	return {"text": text, "right": right, "note": note, "act": act, "arg": arg, "on": on}

static func rows(run, page: int) -> Array:
	match page:
		0:
			return _orders(run)
		1:
			return _trucks(run)
		2:
			return _shop(run)
		3:
			return _company(run)
	return _accounts(run)

static func _orders(run) -> Array:
	var out: Array = []
	if not run.idle() or run.returning_empty:
		out.append(_row(run.order_text(), "", "This order is under way."))
		return out
	var list: Array = run.offers_here()
	for i in list.size():
		var o: Dictionary = list[i]
		var here := "  <  chosen" if i == run.offer_i % list.size() else ""
		if String(o["job"]) == "":
			out.append(_row("Drive empty to %s%s" % [run.dname(String(o["to"])), here], "no pay", "Look for a load at another depot.", "order", i))
			continue
		var d: Dictionary = o["def"]
		var pay := int(d["driver_fee_paise"] if run.mode == "employee" else d["owner_revenue_paise"])
		var why: String = run.market.refusal(o, run.spec) if run.mode == "owner" else ""
		var note := "%s to %s, %d km, %s kg, due in %d h %02d min. " % [run.dname(run.home), run.dname(String(o["to"])), int(o["km"]), Money.group_indian(int(o["kg"])), int(d["due_minutes"]) / 60, int(d["due_minutes"]) % 60]
		if run.mode == "employee":
			note += "Company truck: %s." % run.market.spec_of(run.market.company_truck(o)).display_name
		elif why != "":
			note += why + "."
		out.append(_row(("URGENT  " if bool(o["urgent"]) else "") + String(d["name"]) + here, Money.to_text(pay), note, "order", i, why == ""))
	return out

static func _pct(v: float) -> String:
	return "%d%%" % roundi(v * 100.0)

static func _trucks(run) -> Array:
	var c = run.company
	var out: Array = [_row("You are an owner-driver" if run.mode == "owner" else "You are an employed driver", "change", "Employed: the company pays every cost and you earn a fee. Owner: the freight is yours and so are the costs.", "mode")]
	if c.trucks.is_empty():
		out.append(_row("You own no truck yet", "", "The truck market is on the next page."))
	for t: Dictionary in c.trucks:
		var s = run.market.spec_of(String(t["model"]))
		var who := "hired driver" if String(t["driver"]) != "" else ("in use" if t["id"] == c.active else "parked")
		out.append(_row("%s  %s" % [t["id"], s.display_name], who, "%s. Wear: tyres %s, brakes %s, engine %s, damage %s. Fuel %d L." % [s.short_text(), _pct(t["tyre"]), _pct(t["brake"]), _pct(t["engine"]), _pct(t["damage"]), roundi(t["fuel_l"])], "use", t["id"], String(t["driver"]) == ""))
		var cost: int = c.service_cost(t, s)
		out.append(_row("      Service and repair %s" % t["id"], Money.to_text(cost), "New tyres and brake linings, engine service, body repair, as far as they are worn.", "service", t["id"], cost >= 5000))
		var l: Dictionary = c.loan_of(t["id"])
		out.append(_row("      Sell %s" % t["id"], Money.to_text(c.value(t, s)), "" if l.is_empty() else "Loan: %d of %d instalments paid, %s still owed." % [l["paid"], l["days"], Money.to_text(c.outstanding(l))], "sell", t["id"], String(t["driver"]) == ""))
	return out

static func _shop(run) -> Array:
	var out: Array = []
	var c = run.company
	for id: String in run.market.cfg["company_trucks"]:
		var s = run.market.spec_of(id)
		var q: Dictionary = c.quote(s)
		out.append(_row("%s, on a loan" % s.display_name, Money.to_text(q["deposit"]), "%s. Pay this now, then %s a day for %d days (simulated loan, fictional terms)." % [s.short_text(), Money.to_text(q["daily"]), q["loan"]["days"]], "loan", id, c.funds(run.ledger) >= q["deposit"] and c.trucks.size() < c.slots()))
		out.append(_row("      Buy outright", Money.to_text(q["price"]), s.short_text(), "buy", id, c.funds(run.ledger) >= q["price"] and c.trucks.size() < c.slots()))
	return out

static func _company(run) -> Array:
	var c = run.company
	var out: Array = [_row("Parking space: %d of %d used" % [c.trucks.size(), c.slots()], Money.to_text(c.n("garage_price_paise")), "Buy garage space for %d more trucks." % c.n("garage_step"), "garage", "", c.garage_level < c.n("garage_max_level"))]
	out.append(_row("Hire a driver", Money.to_text(c.n("crew_joining_paise")), "Needs a second truck. Costs %s a day, on days without work as well." % Money.to_text(c.n("crew_wage_paise")), "hire", "", c.free_truck() != ""))
	for d: Dictionary in c.crew:
		out.append(_row("%s drives %s" % [d["name"], d["truck"]], "dismiss", "%d days with you." % d["days"], "dismiss", d["id"]))
	out.append(_row("Close the business until next month", run.MONTHS[run.month() % 12], "No instalments, wages or income until then. A way to drive in another season.", "leave"))
	return out

static func _accounts(run) -> Array:
	var l = run.ledger
	var out: Array = [_row("Your savings", Money.to_text(l.balance("driver")), "Fees earned as an employed driver."), _row("The business", Money.to_text(l.balance("owner")), "Freight, less diesel, tolls, instalments, service and wages.")]
	for loan: Dictionary in run.company.loans:
		if int(loan["paid"]) < int(loan["days"]):
			out.append(_row("Loan %s on %s" % [loan["id"], loan["truck"]], Money.to_text(run.company.outstanding(loan)), "%d of %d instalments paid. The next one is %s." % [loan["paid"], loan["days"], Money.to_text(run.company.instalment(loan, int(loan["paid"]) + 1))]))
	var n: int = l.entries.size()
	for i in mini(n, 10):
		var e: Dictionary = l.entries[n - 1 - i]
		if e["account"] != "employer":
			out.append(_row("%s" % String(e["reason"]).capitalize(), Money.to_text(e["amount_paise"]), "%s, %s" % [e["event_id"], "your savings" if e["account"] == "driver" else "the business"]))
	return out

# Carries out a row. The result is run.last_result.
static func choose(run, veh, row: Dictionary) -> bool:
	var c = run.company
	var stamp: int = run.clock.stamp()
	match String(row["act"]):
		"order":
			return run.pick_offer(int(row["arg"]))
		"mode":
			return run.toggle_mode(veh)
		"use":
			return run.use_truck(veh, String(row["arg"]))
		"service":
			return run.service(veh, String(row["arg"]))
		"sell":
			if run.mode == "owner" and String(row["arg"]) == c.active:
				return run._fail("in_use", "Change to an employed driver first; you are driving this truck")
			return run.company_result(c.sell(String(row["arg"]), run.market.spec_of(String(c.truck(String(row["arg"]))["model"])), run.ledger, stamp))
		"loan", "buy":
			return run.company_result(c.buy(run.market.spec_of(String(row["arg"])), row["act"] == "loan", run.ledger, stamp))
		"garage":
			return run.company_result(c.buy_garage(run.ledger, stamp))
		"hire":
			return run.company_result(c.hire(run.ledger, stamp))
		"dismiss":
			return run.company_result(c.dismiss(String(row["arg"])))
		"leave":
			return run.leave(veh)
	return false
