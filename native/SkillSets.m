#import "SkillSets.h"

NSDictionary *AQWStep(NSNumber *slot) {
    return @{@"slot":slot, @"wait":@NO, @"rulesEnabled":@NO, @"match":@"all", @"rules":@[]};
}
NSString *AQWRuleTitle(NSDictionary *r) {
    NSDictionary *symbols = @{@"below":@"<", @"above":@">", @"lte":@"≤", @"gte":@"≥", @"stacks":@"≥"};
    NSString *subject = [r[@"who"] isEqual:@"self"] ? @"Self" : @"Target";
    NSString *op = r[@"op"];
    if ([r[@"kind"] isEqual:@"aura"]) {
        NSString *detail = [op isEqual:@"missing"] ? @"absent" : [op isEqual:@"present"] ? @"present" :
            [NSString stringWithFormat:@"%@ %@ stacks",symbols[op],r[@"value"]];
        return [NSString stringWithFormat:@"%@ · %@ %@",subject,r[@"name"],detail];
    }
    NSString *metric = [r[@"kind"] isEqual:@"partyhp"] ? @"Party HP" :
        [NSString stringWithFormat:@"%@ %@",subject,[r[@"kind"] isEqual:@"hp"] ? @"health" : @"mana"];
    return [NSString stringWithFormat:@"%@ %@ %@%@",metric,symbols[op],r[@"value"],[r[@"unit"] isEqual:@"raw"] ? @" points" : @"%"];
}
NSString *AQWStepSummary(NSDictionary *step) {
    NSArray *rules = step[@"rules"];
    if ([step[@"rulesEnabled"] isEqual:@NO]) return @"Rules off";
    if (!rules.count) return @"Always";
    NSMutableArray *titles = [NSMutableArray array];
    for (NSDictionary *r in rules) [titles addObject:AQWRuleTitle(r)];
    return [titles componentsJoinedByString:[step[@"match"] isEqual:@"any"] ? @" OR " : @" AND "];
}

@interface AQWSkillSets ()
@property(nonatomic,strong) NSUserDefaults *defaults;
@end

@implementation AQWSkillSets
static NSString *const storage = @"aqw.skillSets.v1";
- (instancetype)initWithDefaults:(NSUserDefaults *)defaults {
    if ((self = [super init])) _defaults = defaults;
    return self;
}
- (NSDictionary *)record:(NSString *)classID {
    return classID.length ? [self.defaults dictionaryForKey:storage][classID] : nil;
}
- (NSArray<NSDictionary *> *)classesForBag:(NSArray<NSDictionary *> *)bag {
    NSDictionary *records = [self.defaults dictionaryForKey:storage];
    NSMutableDictionary *renamed = nil;
    NSMutableSet *owned = [NSMutableSet set];
    for (NSDictionary *item in bag) {
        NSString *key = item[@"id"], *name = item[@"name"];
        [owned addObject:key];
        NSDictionary *record = records[key];
        if ([record[@"sets"] count] && name.length && ![name isEqual:record[@"className"]]) {
            if (!renamed) renamed = [records mutableCopy];
            NSMutableDictionary *updated = [record mutableCopy];
            updated[@"className"] = name;
            renamed[key] = updated;
        }
    }
    if (renamed) [self.defaults setObject:renamed forKey:storage];
    NSMutableArray *saved = [NSMutableArray array];
    for (NSString *key in records) {
        NSDictionary *record = records[key];
        if ([owned containsObject:key] || ![record[@"sets"] count]) continue;
        NSString *name = record[@"className"] ?: [NSString stringWithFormat:@"Class #%@",key];
        [saved addObject:@{@"id":key, @"name":name, @"detail":@"Saved on this device"}];
    }
    [saved sortUsingDescriptors:@[[NSSortDescriptor sortDescriptorWithKey:@"name" ascending:YES selector:@selector(localizedStandardCompare:)],
                                  [NSSortDescriptor sortDescriptorWithKey:@"id" ascending:YES]]];
    return [bag arrayByAddingObjectsFromArray:saved];
}
- (NSArray<NSDictionary *> *)setsFor:(NSString *)classID {
    return [self record:classID][@"sets"] ?: @[];
}
- (NSDictionary *)selectedFor:(NSString *)classID {
    NSDictionary *record = [self record:classID];
    for (NSDictionary *profile in record[@"sets"])
        if ([profile[@"id"] isEqual:record[@"selected"]]) return profile;
    return [self setsFor:classID].firstObject;
}
- (void)write:(NSArray *)sets selected:(NSString *)selected forClass:(NSString *)classID {
    if (!classID.length) return;
    NSMutableDictionary *all = [[self.defaults dictionaryForKey:storage] mutableCopy] ?: [NSMutableDictionary new];
    NSMutableDictionary *record = [all[classID] mutableCopy] ?: [NSMutableDictionary dictionary];
    record[@"sets"] = sets;
    record[@"selected"] = selected ?: @"";
    all[classID] = record;
    [self.defaults setObject:all forKey:storage];
}
- (void)select:(NSString *)setID forClass:(NSString *)classID {
    NSArray *sets = [self setsFor:classID];
    for (NSDictionary *p in sets)
        if ([p[@"id"] isEqual:setID]) { [self write:sets selected:setID forClass:classID]; break; }
}
- (void)save:(NSDictionary *)profile forClass:(NSString *)classID {
    if (!classID.length || ![profile[@"id"] length] || ![profile[@"name"] length] || ![profile[@"steps"] count]) return;
    NSMutableArray *sets = [[self setsFor:classID] mutableCopy];
    NSUInteger index = [sets indexOfObjectPassingTest:^BOOL(NSDictionary *p, NSUInteger i, BOOL *stop) {
        return [p[@"id"] isEqual:profile[@"id"]];
    }];
    if (index == NSNotFound) [sets addObject:profile]; else sets[index] = profile;
    [self write:sets selected:profile[@"id"] forClass:classID];
}
- (void)remove:(NSString *)setID forClass:(NSString *)classID {
    NSString *selected = [self selectedFor:classID][@"id"];
    NSMutableArray *sets = [[self setsFor:classID] mutableCopy];
    for (NSDictionary *p in [sets copy])
        if ([p[@"id"] isEqual:setID]) { [sets removeObject:p]; break; }
    if ([selected isEqual:setID]) selected = [sets.firstObject objectForKey:@"id"];
    [self write:sets selected:selected forClass:classID];
}
- (void)migrateLegacyForEquipped:(NSString *)classID {
    NSArray *old = [self.defaults arrayForKey:@"aqw.rotation.slots"];
    if (!classID.length || !old) return;
    if (old.count > 0 && old.count <= 8 && ![self record:classID]) {
        NSMutableArray *steps = [NSMutableArray array];
        for (id slot in old) if ([@[@2,@3,@4,@5] containsObject:slot]) {
            // Slot-only rotations used to wait for each cooldown in sequence.
            NSMutableDictionary *step = [AQWStep(slot) mutableCopy];
            step[@"wait"] = @YES;
            [steps addObject:step];
        }
        if (steps.count == old.count)
            [self save:@{@"id":@"legacy", @"name":@"Previous rotation", @"steps":steps} forClass:classID];
    }
    [self.defaults removeObjectForKey:@"aqw.rotation.slots"];
}
@end
