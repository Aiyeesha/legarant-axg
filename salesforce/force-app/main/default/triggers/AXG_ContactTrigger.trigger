trigger AXG_ContactTrigger on Contact (before insert) {
    AXG_IdGeneratorHandler.generateContactExternalIds(Trigger.new);
}
