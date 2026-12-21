class_name StunOrder
extends WaitOrder

## Hitstun: put in front of the queue by a hit. Nothing else starts until it ends, and an
## interrupt doesn't cancel it.


func describe() -> String:
	return "stunned %.1f s" % maxf(left, 0)
