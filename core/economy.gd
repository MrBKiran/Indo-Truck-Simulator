extends RefCounted
# Operating-cost arithmetic in integer paise. The numbers are fictional game prices.

const Money = preload("res://core/money.gd")

# Diesel cost for a distance. Fuel economy is given as metres per litre so everything stays integer.
static func fuel_cost_paise(distance_m: int, metres_per_litre: int, price_paise_per_l: int) -> int:
	return Money.round_div(distance_m * price_paise_per_l, metres_per_litre)

# Contribution of one owner-driver leg before fixed costs, as in the design brief's worked example.
static func leg_contribution_paise(gross_paise: int, distance_m: int, metres_per_litre: int, tolls_paise: int, meal_paise: int, price_paise_per_l: int, reserve_paise_per_km: int) -> int:
	var fuel := fuel_cost_paise(distance_m, metres_per_litre, price_paise_per_l)
	var reserve := Money.round_div(distance_m * reserve_paise_per_km, 1000)
	return gross_paise - fuel - tolls_paise - reserve - meal_paise
