// SPDX-License-Identifier: GPL-2.0-or-later
#include <linux/acpi.h>
#include <linux/dmi.h>
#include <linux/module.h>
#include <linux/platform_device.h>

/* Lenovo's LEN009E table provides GDST (read EC state) and DOST (its cache). */
static int read_state(struct device *dev, const char *method, u64 *state)
{
	unsigned long long ready, value;
	acpi_status status;

	status = acpi_evaluate_integer(NULL, "\\_SB.ECLT.ECLA", NULL, &ready);
	if (ACPI_FAILURE(status) || !ready)
		return -EAGAIN;
	status = acpi_evaluate_integer(ACPI_HANDLE(dev), (acpi_string)method, NULL, &value);
	if (ACPI_FAILURE(status) || value > 1)
		return -EIO;
	*state = value;
	return 0;
}

static ssize_t dock_state_show(struct device *dev, struct device_attribute *attr, char *buf)
{
	u64 value;
	int err = read_state(dev, "GDST", &value);

	return err ? err : sysfs_emit(buf, "%llu\n", value);
}
static DEVICE_ATTR_RO(dock_state);

static ssize_t cached_state_show(struct device *dev, struct device_attribute *attr, char *buf)
{
	u64 value;
	int err = read_state(dev, "DOST", &value);

	return err ? err : sysfs_emit(buf, "%llu\n", value);
}
static DEVICE_ATTR_RO(cached_state);

static struct attribute *fold_attrs[] = {
	&dev_attr_dock_state.attr,
	&dev_attr_cached_state.attr,
	NULL,
};
ATTRIBUTE_GROUPS(fold);

static int fold_probe(struct platform_device *pdev)
{
	if (!dmi_match(DMI_PRODUCT_FAMILY, "ThinkPad X1 Fold Gen 1") ||
	    !acpi_has_method(ACPI_HANDLE(&pdev->dev), "GDST") ||
	    !acpi_has_method(ACPI_HANDLE(&pdev->dev), "DOST"))
		return -ENODEV;
	return 0;
}

static const struct acpi_device_id fold_ids[] = {
	{ "LEN009E", 0 },
	{ }
};
MODULE_DEVICE_TABLE(acpi, fold_ids);

static struct platform_driver fold_driver = {
	.probe = fold_probe,
	.driver = {
		.name = "x1_fold_dock",
		.acpi_match_table = fold_ids,
		.dev_groups = fold_groups,
	},
};
module_platform_driver(fold_driver);
MODULE_LICENSE("GPL");
MODULE_DESCRIPTION("Read the ThinkPad X1 Fold Gen 1 keyboard dock state");
